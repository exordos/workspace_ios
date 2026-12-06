//
//  EventHandler.swift
//  Workspace
//
//

import Foundation
import Combine
import SwiftData
import CryptoKit

final class EventHandler {

    struct InitialLoadingData {
        let streams: [StreamResponseData]
        let topics: [TopicResponseData]
        let streamBindings: [StreamBindingResponseData]
        let users: [UserResponseData]
        var folders: [FolderResponseData]
        var drafts: [DraftResponseData]
        var messageReactions: [MessageReactionResponseData]
        var messages: [MessageResponseData]
    }

    private var apiClient: APIClient
    let userProfile: UserProfile

    private var cancellables: Set<AnyCancellable> = []

    var meetUrl: String = ""

    var ownUser: UserResponseData?

    var loadingState: LoadingState = .initialized {
        didSet {
            loadingStateSubject.send(loadingState)
        }
    }

    private let loadingStateSubject = CurrentValueSubject<LoadingState, Never>(.initialized)
    var loadingStatePublisher: AnyPublisher<LoadingState, Never> {
        loadingStateSubject.eraseToAnyPublisher()
    }

    var initialLoadingErrorViewModel: ScreenErrorViewModel? {
        didSet {
            initialLoadingErrorSubject.send(initialLoadingErrorViewModel)
        }
    }

    private let initialLoadingErrorSubject = CurrentValueSubject<ScreenErrorViewModel?, Never>(nil)
    var initialLoadingErrorPublisher: AnyPublisher<ScreenErrorViewModel?, Never> {
        initialLoadingErrorSubject.eraseToAnyPublisher()
    }

    private var listenTask: Task<Void, Never>?

    init(apiClient: APIClient, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.userProfile = userProfile

        sendPushNotificationTokenIfAble()

        NotificationCenter.default.addObserver(self, selector: #selector(sendPushNotificationTokenIfAble), name: .newApnsToken, object: nil)
    }

    @objc func sendPushNotificationTokenIfAble() {
        guard let apnsKeyUuid = userProfile.selectedServer?.apnsKeyUuid, let publicKey = KeychainService.apnsPublicKey(with: apnsKeyUuid) else { return }

        if userProfile.accessToken != nil, let pushToken = PushTokenRepository.shared.getToken() {
            let encryption = SendApnsTokenRequest.Encryption(keyUuid: apnsKeyUuid, publicKey: publicKey.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_"))
            apiClient.createPublisher(for: SendApnsTokenRequest(deviceUuid: userProfile.deviceId, token: pushToken, encryption: encryption))
                .receive(on: DispatchQueue.main)
                .sink { _ in } receiveValue: { _ in}
                .store(in: &cancellables)
        }
    }

    func shouldRequestEncryptionKey(for stream: StreamData) -> Bool {
        guard stream.hasEncryption, let selectedServer = userProfile.selectedServer else { return false }
        return !selectedServer.encryptedChatKeys.contains { $0.uuid.lowercased() == stream.currentEncryptionKeyUuid?.lowercased() }
    }

    func loadServerSettings() {
        initialLoadingErrorViewModel = nil
        loadingState = .loading
        apiClient.createPublisher(for: ServerSettingsRequest(with: userProfile.selectedServer?.baseUrl ?? ""))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.initialLoadingFailed()
                }
            } receiveValue: { [weak self] response in
                guard let self else { return }
                meetUrl = response.meetUrl
                loadOwnUser()
            }
            .store(in: &cancellables)
    }

    func loadOwnUser() {
        apiClient.createPublisher(for: OwnUserRequest())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.initialLoadingFailed()
                }
            } receiveValue: { [weak self] response in
                self?.ownUser = response

                self?.loadInitialData(with: response)
            }
            .store(in: &cancellables)
    }

    func loadInitialData(with ownUser: UserResponseData) {
        Publishers.Zip4(apiClient.createPublisher(for: UsersRequest()), apiClient.createPublisher(for: StreamsRequest()), apiClient.createPublisher(for: TopicsRequest()), apiClient.createPublisher(for: StreamBindingsRequest()))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.initialLoadingFailed()
                }
            } receiveValue: { [weak self] usersResponse, streamsResponse, topicsResponse, streamBindingsResponse in
                guard let self else { return }
                let initialData = InitialLoadingData(streams: streamsResponse, topics: topicsResponse, streamBindings: streamBindingsResponse, users: usersResponse, folders: [], drafts: [], messageReactions: [], messages: [])
                self.loadAdditionalData(to: initialData, with: ownUser)
            }
            .store(in: &cancellables)
    }

    func loadAdditionalData(to initialData: InitialLoadingData, with ownUser: UserResponseData) {
        Publishers.Zip3(apiClient.createPublisher(for: MessageReactionsRequest(userUuid: ownUser.uuid)), apiClient.createPublisher(for: DraftsRequest()), apiClient.createPublisher(for: FoldersRequest()))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.initialLoadingFailed()
                }
            } receiveValue: { [weak self] messageReactionsResponse, draftsResponse, foldersResponse in
                guard let self else { return }
                var updatedData = initialData
                updatedData.messageReactions = messageReactionsResponse
                updatedData.drafts = draftsResponse
                updatedData.folders = foldersResponse
                loadMessages(with: updatedData)
            }
            .store(in: &cancellables)
    }

    func loadMessages(with initialData: InitialLoadingData) {
        let streamMessageUuids = Set(initialData.streams.compactMap { $0.lastMessageUuid })
        let topicMessageUuids = Set(initialData.topics.compactMap { $0.lastMessageUuid })
        let messageUuids = Array(topicMessageUuids.union(streamMessageUuids))
        var startIndex = messageUuids.startIndex
        loadMessagesBatch(initialData: initialData, startIndex: startIndex, messageUuids: messageUuids)
    }

    func loadMessagesBatch(initialData: InitialLoadingData, startIndex: Int, messageUuids: [String]) {
        let batchSize = 100
        let endIndex = messageUuids.index(startIndex, offsetBy: batchSize, limitedBy: messageUuids.endIndex) ?? messageUuids.endIndex
        let batch = Array(messageUuids[startIndex..<endIndex])
        apiClient.createPublisher(for: MessagesByIdsRequest(messageIds: batch))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.initialLoadingFailed()
                }
            } receiveValue: { [weak self] messagesResponse in
                guard let self else { return }

                var updatedData = initialData
                updatedData.messages.append(contentsOf: messagesResponse)

                let newStartIndex = endIndex
                if newStartIndex < messageUuids.endIndex {
                    self.loadMessagesBatch(initialData: updatedData, startIndex: newStartIndex, messageUuids: messageUuids)
                } else {
                    self.loadingState = .loaded
                    self.setInitialData(updatedData)
                }
            }
            .store(in: &cancellables)
    }

    func setInitialData(_ initialData: InitialLoadingData) {
        do {
            for newUserResponseData in initialData.users {
                let userUuid = newUserResponseData.uuid
                let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                    user.uuid == userUuid
                })
                let users = try userProfile.context.fetch(userFetchDescriptor)
                let user = users.first
                if let user {
                    user.avatar = newUserResponseData.avatar
                    user.email = newUserResponseData.email
                    user.firstName = newUserResponseData.firstName
                    user.lastName = newUserResponseData.lastName
                    user.status = newUserResponseData.status
                    user.statusEmoji = newUserResponseData.statusEmoji
                    user.statusText = newUserResponseData.statusText
                } else {
                    let newUserData = UserData(with: newUserResponseData)
                    userProfile.context.insert(newUserData)
                }
            }

            for newStreamResponseData in initialData.streams {
                let streamUuid = newStreamResponseData.uuid
                let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                    stream.uuid == streamUuid
                })
                let streams = try userProfile.context.fetch(streamFetchDescriptor)
                let stream = streams.first
                if let stream {
                    stream.unreadCount = newStreamResponseData.unreadCount
                    stream.activeUnreadCount = newStreamResponseData.activeUnreadCount
                    stream.passiveUnreadCount = newStreamResponseData.passiveUnreadCount
                    stream.name = newStreamResponseData.name
                    stream.isArchived = newStreamResponseData.isArchived
                    stream.currentEncryptionKeyUuid = newStreamResponseData.currentEncryptionKeyUuid
                    stream.notificationMode = newStreamResponseData.notificationMode
                    stream.role = newStreamResponseData.role
                    stream.avatar = newStreamResponseData.avatar
                } else {
                    let newStreamData = StreamData(from: newStreamResponseData)
                    if let directUserUuid = newStreamResponseData.directUserUuid {
                        let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                            user.uuid == directUserUuid
                        })
                        let users = try? userProfile.context.fetch(userFetchDescriptor)
                        let directUser = users?.first
                        newStreamData.directUser = directUser
                    }
                    userProfile.context.insert(newStreamData)
                }
            }

            for newTopicResponseData in initialData.topics {
                let topicUuid = newTopicResponseData.uuid
                let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                    topic.uuid == topicUuid
                })
                let topic = try userProfile.context.fetch(topicFetchDescriptor).first
                if let topic {
                    topic.isDefault = newTopicResponseData.isDefault
                    topic.isDone = newTopicResponseData.isDone
                    topic.color = newTopicResponseData.color
                    topic.unreadCount = newTopicResponseData.unreadCount
                    let notificationMode: TopicNotificationMode
                    switch newTopicResponseData.notificationMode {
                    case .default:
                        notificationMode = .default
                    case .follow:
                        notificationMode = .follow
                    case .mute:
                        notificationMode = .mute
                    case .unmute:
                        notificationMode = .unmute
                    }
                    topic.notificationMode = notificationMode
                } else {
                    let streamUuid = newTopicResponseData.streamUuid
                    let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                        stream.uuid == streamUuid
                    })
                    let streams = try? userProfile.context.fetch(streamFetchDescriptor)
                    let stream = streams?.first
                    if let stream {
                        let newTopicData = TopicData(from: newTopicResponseData, stream: stream)
                        userProfile.context.insert(newTopicData)
                    }
                }
            }

            try userProfile.context.save()

            for newMessageResponseData in initialData.messages {
                addReferenceMessage(with: newMessageResponseData)
            }

            for newStreamBindingResponseData in initialData.streamBindings {
                let streamBindingUuid = newStreamBindingResponseData.uuid
                let streamBindingFetchDescriptor = FetchDescriptor<StreamBindingData>(predicate: #Predicate{ streamBinding in
                    streamBinding.uuid == streamBindingUuid
                })
                let streamBindings = try userProfile.context.fetch(streamBindingFetchDescriptor)
                let streamBinding = streamBindings.first
                if let streamBinding {
                    streamBinding.role = newStreamBindingResponseData.role
                } else {
                    let streamUuid = newStreamBindingResponseData.streamUuid
                    let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                        stream.uuid == streamUuid
                    })
                    let streams = try userProfile.context.fetch(streamFetchDescriptor)

                    let stream = streams.first

                    let userUuid = newStreamBindingResponseData.userUuid
                    let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                        user.uuid == userUuid
                    })
                    let users = try userProfile.context.fetch(userFetchDescriptor)
                    let user = users.first

                    if let stream, let user {
                        let newStreamBindingData = StreamBindingData(uuid: newStreamBindingResponseData.uuid, role: newStreamBindingResponseData.role, stream: stream, user: user)
                        userProfile.context.insert(newStreamBindingData)
                    }
                }
            }

            for newMessageReactionResponseData in initialData.messageReactions {
                let messageReactionUuid = newMessageReactionResponseData.uuid
                let messageReactionFetchDescriptor = FetchDescriptor<MessageReactionData>(predicate: #Predicate{ messageReaction in
                    messageReaction.uuid == messageReactionUuid
                })
                let messageReactions = try userProfile.context.fetch(messageReactionFetchDescriptor)
                let messageReaction = messageReactions.first
                if messageReaction == nil {
                    let userUuid = newMessageReactionResponseData.userUuid
                    let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                        user.uuid == userUuid
                    })
                    let users = try userProfile.context.fetch(userFetchDescriptor)
                    let user = users.first

                    if let user {
                        let newMessageReactionData = MessageReactionData(with: newMessageReactionResponseData, user: user)
                        userProfile.context.insert(newMessageReactionData)
                    }
                }
            }

            for folderResponseData in initialData.folders {
                let folderUuid = folderResponseData.uuid
                let folderFetchDescriptor = FetchDescriptor<FolderData>(predicate: #Predicate{ folder in
                    folder.uuid == folderUuid
                })
                let folders = try userProfile.context.fetch(folderFetchDescriptor)
                let folder = folders.first
                if let folder {
                    folder.unreadCount = folderResponseData.unreadCount
                } else {
                    let newFolderData = FolderData(with: folderResponseData)
                    userProfile.context.insert(newFolderData)
                }
                if let folderItemsResponseData = folderResponseData.folderItems {
                    for newFolderItemResponseData in folderItemsResponseData {
                        let folderItemUuid = newFolderItemResponseData.uuid
                        let folderItemFetchDescriptor = FetchDescriptor<FolderItemData>(predicate: #Predicate{ folderItem in
                            folderItem.uuid == folderItemUuid
                        })
                        let folderItems = try userProfile.context.fetch(folderItemFetchDescriptor)
                        let folderItem = folderItems.first
                        if let folderItem {
                            folderItem.unreadCount = newFolderItemResponseData.unreadCount
                        } else {
                            let folderUuid = folderResponseData.uuid
                            let folderFetchDescriptor = FetchDescriptor<FolderData>(predicate: #Predicate{ folder in
                                folder.uuid == folderUuid
                            })
                            let folders = try userProfile.context.fetch(folderFetchDescriptor)
                            let folder = folders.first

                            let streamUuid = newFolderItemResponseData.streamUuid
                            let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                                stream.uuid == streamUuid
                            })
                            let streams = try userProfile.context.fetch(streamFetchDescriptor)
                            let stream = streams.first

                            if let folder, let stream {
                                let newFolderItemData = FolderItemData(with: newFolderItemResponseData, stream: stream, folder: folder)
                                userProfile.context.insert(newFolderItemData)
                            }
                        }
                    }
                }
            }

            for newDraftResponseData in initialData.drafts {
                let draftUuid = newDraftResponseData.uuid
                let draftFetchDescriptor = FetchDescriptor<DraftData>(predicate: #Predicate{ draft in
                    draft.uuid == draftUuid
                })
                let drafts = try userProfile.context.fetch(draftFetchDescriptor)
                let draft = drafts.first
                if let draft {
                    let payload: MessagePayload
                    switch newDraftResponseData.payload {
                    case let .e2ee(e2eePayload):
                        payload = .e2ee(.init(kind: .e2ee, content: e2eePayload.content, keyUuid: e2eePayload.keyUuid))
                    case let .keyAnnounced(keyAnnouncedPayload):
                        payload = .keyAnnounced(.init(kind: .keyAnnounced, keyUuid: keyAnnouncedPayload.keyUuid))
                    case let .keyGrant(keyGrantPayload):
                        payload = .keyGrant(.init(kind: .keyGrant, keyUuid: keyGrantPayload.keyUuid, requestMessageUuid: keyGrantPayload.requestMessageUuid, senderDeviceId: keyGrantPayload.senderDeviceId, recipientDeviceId: keyGrantPayload.recipientDeviceId, content: keyGrantPayload.content))
                    case let .keyReject(keyRejectPayload):
                        payload = .keyReject(.init(kind: .keyReject, keyUuid: keyRejectPayload.keyUuid, requestMessageUuid: keyRejectPayload.requestMessageUuid, senderDeviceId: keyRejectPayload.senderDeviceId, recipientDeviceId: keyRejectPayload.recipientDeviceId))
                    case let .keyRequest(keyRequestPayload):
                        payload = .keyRequest(.init(kind: .keyRequest, keyUuid: keyRequestPayload.keyUuid, deviceId: keyRequestPayload.deviceId, deviceName: keyRequestPayload.deviceName, publicKey: keyRequestPayload.publicKey))
                    case let .markdown(markdownPayload):
                        payload = .markdown(.init(kind: .markdown, content: markdownPayload.content))
                    case .undefined:
                        payload = .undefined
                    }
                    draft.payload = payload
                    draft.revision = newDraftResponseData.revision
                    draft.updatedAt = newDraftResponseData.updatedAt
                } else {
                    let streamUuid = newDraftResponseData.streamUuid
                    let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                        stream.uuid == streamUuid
                    })
                    let streams = try userProfile.context.fetch(streamFetchDescriptor)
                    let stream = streams.first

                    let topicUuid = newDraftResponseData.topicUuid
                    let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                        topic.uuid == topicUuid
                    })
                    let topic = try userProfile.context.fetch(topicFetchDescriptor).first

                    if let stream, let topic {
                        let newDraft = DraftData(with: newDraftResponseData, stream: stream, topic: topic)
                        userProfile.context.insert(newDraft)
                    }
                }
            }

            try userProfile.context.save()
            start()
        } catch {
            print(error)
        }
    }

    func addReferenceMessage(with newMessageResponseData: MessageResponseData) {
        let messageUuid = newMessageResponseData.uuid
        let messageFetchDescriptor = FetchDescriptor<ReferenceMessageData>(predicate: #Predicate{ message in
            message.uuid == messageUuid
        })
        do {
            let messages = try userProfile.context.fetch(messageFetchDescriptor)
            let message = messages.first
            if let message {
                let payload: MessagePayload
                switch newMessageResponseData.payload {
                case let .e2ee(e2eePayload):
                    payload = .e2ee(.init(kind: .e2ee, content: e2eePayload.content, keyUuid: e2eePayload.keyUuid))
                case let .keyAnnounced(keyAnnouncedPayload):
                    payload = .keyAnnounced(.init(kind: .keyAnnounced, keyUuid: keyAnnouncedPayload.keyUuid))
                case let .keyGrant(keyGrantPayload):
                    payload = .keyGrant(.init(kind: .keyGrant, keyUuid: keyGrantPayload.keyUuid, requestMessageUuid: keyGrantPayload.requestMessageUuid, senderDeviceId: keyGrantPayload.senderDeviceId, recipientDeviceId: keyGrantPayload.recipientDeviceId, content: keyGrantPayload.content))
                case let .keyReject(keyRejectPayload):
                    payload = .keyReject(.init(kind: .keyReject, keyUuid: keyRejectPayload.keyUuid, requestMessageUuid: keyRejectPayload.requestMessageUuid, senderDeviceId: keyRejectPayload.senderDeviceId, recipientDeviceId: keyRejectPayload.recipientDeviceId))
                case let .keyRequest(keyRequestPayload):
                    payload = .keyRequest(.init(kind: .keyRequest, keyUuid: keyRequestPayload.keyUuid, deviceId: keyRequestPayload.deviceId, deviceName: keyRequestPayload.deviceName, publicKey: keyRequestPayload.publicKey))
                case let .markdown(markdownPayload):
                    payload = .markdown(.init(kind: .markdown, content: markdownPayload.content))
                case .undefined:
                    payload = .undefined
                }
                message.payload = payload
                message.reactions = newMessageResponseData.reactions
            } else {
                let streamUuid = newMessageResponseData.streamUuid
                let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                    stream.uuid == streamUuid
                })
                let streams = try userProfile.context.fetch(streamFetchDescriptor)
                let stream = streams.first

                let topicUuid = newMessageResponseData.topicUuid
                let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                    topic.uuid == topicUuid
                })
                let topic = try userProfile.context.fetch(topicFetchDescriptor).first

                let userUuid = newMessageResponseData.authorUuid
                let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                    user.uuid == userUuid
                })
                let users = try userProfile.context.fetch(userFetchDescriptor)
                let author = users.first

                if let stream, let topic, let author {
                    let newMessage = ReferenceMessageData(with: newMessageResponseData, stream: stream, topic: topic, author: author)
                    userProfile.context.insert(newMessage)
                }
            }
        } catch {
            print(error)
        }
    }

    func addMessageReaction(_ messageReaction: MessageReactionResponseData) {
        let userUuid = messageReaction.userUuid
        let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
            user.uuid == userUuid
        })
        let users = try? userProfile.context.fetch(userFetchDescriptor)
        let user = users?.first
        if let user {
            let messageReactionData = MessageReactionData(with: messageReaction, user: user)
            userProfile.context.insert(messageReactionData)
            try? userProfile.context.save()
        }
    }

    func deleteMessageReaction(_ messageReaction: MessageReactionResponseData) {
        let messageReactionUuid = messageReaction.uuid
        let messageReactionFetchDescriptor = FetchDescriptor<MessageReactionData>(predicate: #Predicate{ messageReaction in
            messageReaction.uuid == messageReactionUuid
        })
        let messageReactions = try? userProfile.context.fetch(messageReactionFetchDescriptor)
        let messageReactionData = messageReactions?.first
        if let messageReactionData {
            userProfile.context.delete(messageReactionData)
            try? userProfile.context.save()
        }
    }

    func setInitialUsers(_ users: [UserResponseData]) {
        for userResponse in users {
            let user = UserData(with: userResponse)
            userProfile.context.insert(user)
        }
    }

    func addUser(_ userResponse: UserResponseData) {
        let user = UserData(with: userResponse)
        userProfile.context.insert(user)
    }

    func updateUser(_ userResponse: UserResponseData) {
        let user = UserData(with: userResponse)
        userProfile.context.insert(user)
        try? userProfile.context.save()
    }

    func processFolder(_ folderResponseData: FolderResponseData) {
        let folderUuid = folderResponseData.uuid
        let folderFetchDescriptor = FetchDescriptor<FolderData>(predicate: #Predicate{ folder in
            folder.uuid == folderUuid
        })
        let folders = try? userProfile.context.fetch(folderFetchDescriptor)
        let folder = folders?.first
        if let folder {
            updateFolder(folder, with: folderResponseData)
        } else {
            addFolder(folderResponseData)
        }
    }

    func addFolder(_ folderResponseData: FolderResponseData) {
        let folderData = FolderData(with: folderResponseData)
        userProfile.context.insert(folderData)
        if let folderItems = folderResponseData.folderItems {
            for folderItem in folderItems {
                processFolderItem(folderItem, for: folderData)
            }
        }
    }

    func updateFolder(_ folderData: FolderData, with folderResponseData: FolderResponseData) {
        folderData.unreadCount = folderResponseData.unreadCount
    }

    func processFolderItem(_ folderItemResponseData: FolderItem, for folder: FolderData) {
        let folderItemUuid = folderItemResponseData.uuid
        let folderItemFetchDescriptor = FetchDescriptor<FolderItemData>(predicate: #Predicate{ folderItem in
            folderItem.uuid == folderItemUuid
        })
        let folderItems = try? userProfile.context.fetch(folderItemFetchDescriptor)
        let folderItem = folderItems?.first
        if let folderItem {
            updateFolderItem(folderItem, with: folderItemResponseData)
        } else {
            addFolderItem(folderItemResponseData, to: folder)
        }
    }

    func addFolderItem(_ folderItemResponseData: FolderItem, to folder: FolderData) {
        let streamUuid = folderItemResponseData.streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        if let stream {
            let folderItemData = FolderItemData(with: folderItemResponseData, stream: stream, folder: folder)
            userProfile.context.insert(folderItemData)
        }
    }

    func updateFolderItem(_ folderItemData: FolderItemData, with folderItemResponseData: FolderItem) {
        folderItemData.unreadCount = folderItemResponseData.unreadCount
    }

    func setInitialStreams(_ streams: [StreamResponseData]) {
        for streamResponse in streams {
            let stream = StreamData(from: streamResponse)
            userProfile.context.insert(stream)
            try? userProfile.context.save()
        }
    }

    func addStream(_ streamResponse: StreamResponseData) {
        let stream = StreamData(from: streamResponse)
        userProfile.context.insert(stream)
    }

    func updateStream(_ streamResponse: StreamResponseData) {
        let stream = StreamData(from: streamResponse)
        userProfile.context.insert(stream)
        try? userProfile.context.save()
    }

    func setInitialTopics(_ topics: [TopicResponseData]) {
        for topicResponse in topics {
            addTopic(topicResponse)
        }
    }

    func addTopic(_ topicResponse: TopicResponseData) {
        let streamUuid = topicResponse.streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        if let stream {
            let topic = TopicData(from: topicResponse, stream: stream)
            userProfile.context.insert(topic)
            try? userProfile.context.save()
        }
    }

    func updateTopic(_ topicResponse: TopicResponseData) {
        let topicUuid = topicResponse.uuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? userProfile.context.fetch(topicFetchDescriptor).first
        if let topic {
            topic.isDefault = topicResponse.isDefault
            topic.isDone = topicResponse.isDone
            topic.color = topicResponse.color
            topic.unreadCount = topicResponse.unreadCount
            let notificationMode: TopicNotificationMode
            switch topicResponse.notificationMode {
            case .default:
                notificationMode = .default
            case .follow:
                notificationMode = .follow
            case .mute:
                notificationMode = .mute
            case .unmute:
                notificationMode = .unmute
            }
            topic.notificationMode = notificationMode
        }
    }

    func addDraft(_ draftResponseData: DraftResponseData) {
        let streamUuid = draftResponseData.streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = draftResponseData.topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? userProfile.context.fetch(topicFetchDescriptor).first
        if let stream, let topic {
            let draft = DraftData(with: draftResponseData, stream: stream, topic: topic)

            userProfile.context.insert(draft)


            try? userProfile.context.save()
        }
    }

    func updateDraft(_ draft: DraftResponseData) {
        addDraft(draft)
    }

    func addBinding(_ bindingResponseData: StreamBindingResponseData) {
        let streamUuid = bindingResponseData.streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let userUuid = bindingResponseData.userUuid
        let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
            user.uuid == userUuid
        })
        let users = try? userProfile.context.fetch(userFetchDescriptor)
        let user = users?.first
        if let stream, let user {
            let streamBindingData = StreamBindingData(uuid: bindingResponseData.uuid, role: bindingResponseData.role, stream: stream, user: user)

            userProfile.context.insert(streamBindingData)


            try? userProfile.context.save()
        }
    }

    func updateBinding(_ binding: StreamBindingResponseData) {
        addBinding(binding)
    }

//    func setInitialMessagePool(_ messagePool: [MessageResponseData]) {
//        let messagesWithAuthor = messagePool.map {
//            var messageWithAuthor = $0
////            let author = users.first(where: { $0.uuid == messageWithAuthor.authorUuid })
////            messageWithAuthor.author = author
//            return messageWithAuthor
//        }
//        self.messagePool = messagesWithAuthor
//    }

    func addMessagesWithReferences(_ messageResponseDataArray: [MessageResponseData], streamUuid: String, topicUuid: String) {
        do {
            let newReferenceMessageIds = referenceMessageIds(for: messageResponseDataArray, streamUuid: streamUuid)

            let referenceMessagesDescriptor = FetchDescriptor<ReferenceMessageData>(predicate: #Predicate{ referenceMessage in
                referenceMessage.stream?.uuid == streamUuid && referenceMessage.topic?.uuid == topicUuid
            })
            let referenceMessages = try userProfile.context.fetch(referenceMessagesDescriptor)
            let referenceMessageIds = referenceMessages.map { $0.uuid }

            let messagesDescriptor = FetchDescriptor<MessageData>(predicate: #Predicate{ message in
                message.stream?.uuid == streamUuid && message.topic?.uuid == topicUuid
            })
            let messages = try userProfile.context.fetch(messagesDescriptor)
            let messageIds = messages.map { $0.uuid }

            let referenceMessageIdsToLoad = newReferenceMessageIds.filter {
                !referenceMessageIds.contains($0) && !messageIds.contains($0)
            }

            let messageResponseToSave = messageResponseDataArray.filter {  messageResponseData in
                let message = messages.first { $0.uuid == messageResponseData.uuid && $0.updatedAt == messageResponseData.updatedAt }
                return message == nil
            }

            if !referenceMessageIdsToLoad.isEmpty {
                loadMessagesWithReferences(referenceMessageIds: referenceMessageIds, messageResponseToSave, streamUuid: streamUuid, topicUuid: topicUuid)
            } else if !messageResponseToSave.isEmpty {
                addMessages(messageResponseToSave, streamUuid: streamUuid, topicUuid: topicUuid)
            }
        } catch {
            print(error)
        }
    }

    func loadMessagesWithReferences(referenceMessageIds: [String],_ messageResponseDataArray: [MessageResponseData], streamUuid: String, topicUuid: String) {
        do {
            let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                stream.uuid == streamUuid
            })
            let streams = try userProfile.context.fetch(streamFetchDescriptor)
            let stream = streams.first

            let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                topic.uuid == topicUuid
            })
            let topic = try userProfile.context.fetch(topicFetchDescriptor).first

            let usersFetchDescriptor = FetchDescriptor<UserData>()
            let users = try userProfile.context.fetch(usersFetchDescriptor)

            apiClient.createPublisher(for: MessagesByIdsRequest(messageIds: referenceMessageIds))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] completion in
                    if case let .failure(error) = completion {
                        self?.addMessages(messageResponseDataArray, streamUuid: streamUuid, topicUuid: topicUuid)
                    }
                } receiveValue: { [weak self] messagesResponse in
                    guard let self else { return }

                    for newMessageResponseData in messagesResponse {
                        let author = users.first { $0.uuid == newMessageResponseData.authorUuid }
                        if let stream, let topic, let author {
                            let newMessage = ReferenceMessageData(with: newMessageResponseData, stream: stream, topic: topic, author: author)
                            userProfile.context.insert(newMessage)
                        }
                    }
                    let newReferenceMessageIds = self.referenceMessageIds(for: messagesResponse, streamUuid: streamUuid)
                    if !newReferenceMessageIds.isEmpty {
                        self.loadMessagesWithReferences(referenceMessageIds: newReferenceMessageIds, messageResponseDataArray, streamUuid: streamUuid, topicUuid: topicUuid)
                    } else {
                        self.addMessages(messageResponseDataArray, streamUuid: streamUuid, topicUuid: topicUuid)
                    }
                }
                .store(in: &cancellables)
        } catch {
            addMessages(messageResponseDataArray, streamUuid: streamUuid, topicUuid: topicUuid)
        }
    }

    func addMessages(_ messageResponseDataArray: [MessageResponseData], streamUuid: String, topicUuid: String) {

        let streamUuid = streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? userProfile.context.fetch(topicFetchDescriptor).first
        if let stream, let topic {
            for messageResponseData in messageResponseDataArray {
                addMessage(messageResponseData, streamData: stream, topicData: topic)
            }
        }
    }

    func referenceMessageIds(for messageResponseDataArray: [MessageResponseData], streamUuid: String) -> [String] {
        var referenceMessageIds: [String] = []

        for messageResponseData in messageResponseDataArray {
            switch messageResponseData.payload {
            case .markdown(let markdown):
                let messageParts = MarkdownPayloadParser.parse(markdown.content)
                messageParts.forEach { messagePart in
                    if case let .quote(_, uuid, _) = messagePart {
                        referenceMessageIds.append(uuid)
                    }
                }
            case let .e2ee(e2ee):
                let payload: MessagePayload.E2ee = .init(kind: .e2ee, content: e2ee.content, keyUuid: e2ee.keyUuid)
                if let text = decryptedMessage(from: payload, currentStreamUuid: streamUuid) {
                    let messageParts = MarkdownPayloadParser.parse(text)
                    messageParts.forEach { messagePart in
                        if case let .quote(_, uuid, _) = messagePart {
                            referenceMessageIds.append(uuid)
                        }
                    }
                }
            case let .keyGrant(keyGrant):
                referenceMessageIds.append(keyGrant.requestMessageUuid)
            case let .keyReject(keyReject):
                referenceMessageIds.append(keyReject.requestMessageUuid)
            default:
                break
            }
        }

        return referenceMessageIds
    }

    func addMessage(_ messageResponseData: MessageResponseData, streamData: StreamData, topicData: TopicData) {
        do {
            let userUuid = messageResponseData.authorUuid
            let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                user.uuid == userUuid
            })
            let users = try userProfile.context.fetch(userFetchDescriptor)
            let author = users.first
            let messageUuid = messageResponseData.uuid
            let messageFetchDescriptor = FetchDescriptor<MessageData>(predicate: #Predicate{ message in
                message.uuid == messageUuid
            })
            let messages = try userProfile.context.fetch(messageFetchDescriptor)
            let message = messages.first
            if let message {
                let payload: MessagePayload
                switch messageResponseData.payload {
                case let .e2ee(e2eePayload):
                    payload = .e2ee(.init(kind: .e2ee, content: e2eePayload.content, keyUuid: e2eePayload.keyUuid))
                case let .keyAnnounced(keyAnnouncedPayload):
                    payload = .keyAnnounced(.init(kind: .keyAnnounced, keyUuid: keyAnnouncedPayload.keyUuid))
                case let .keyGrant(keyGrantPayload):
                    payload = .keyGrant(.init(kind: .keyGrant, keyUuid: keyGrantPayload.keyUuid, requestMessageUuid: keyGrantPayload.requestMessageUuid, senderDeviceId: keyGrantPayload.senderDeviceId, recipientDeviceId: keyGrantPayload.recipientDeviceId, content: keyGrantPayload.content))
                case let .keyReject(keyRejectPayload):
                    payload = .keyReject(.init(kind: .keyReject, keyUuid: keyRejectPayload.keyUuid, requestMessageUuid: keyRejectPayload.requestMessageUuid, senderDeviceId: keyRejectPayload.senderDeviceId, recipientDeviceId: keyRejectPayload.recipientDeviceId))
                case let .keyRequest(keyRequestPayload):
                    payload = .keyRequest(.init(kind: .keyRequest, keyUuid: keyRequestPayload.keyUuid, deviceId: keyRequestPayload.deviceId, deviceName: keyRequestPayload.deviceName, publicKey: keyRequestPayload.publicKey))
                case let .markdown(markdownPayload):
                    payload = .markdown(.init(kind: .markdown, content: markdownPayload.content))
                case .undefined:
                    payload = .undefined
                }
                message.payload = payload
                message.author = author
                message.reactions = messageResponseData.reactions
            } else {

                if let author {
                    let newMessage = MessageData(with: messageResponseData, stream: streamData, topic: topicData, author: author)
                    userProfile.context.insert(newMessage)
                }
            }
        } catch {
            print(error)
        }
    }

    

    func addMessage(_ messageResponseData: MessageResponseData) {
        let streamUuid = messageResponseData.streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? userProfile.context.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = messageResponseData.topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? userProfile.context.fetch(topicFetchDescriptor).first
        if let stream, let topic {
            addMessage(messageResponseData, streamData: stream, topicData: topic)
        }
    }

    func updateMessage(_ messageResponseData: MessageResponseData) {
        addMessage(messageResponseData)
    }

    func initialLoadingFailed() {
        loadingState = .error
        initialLoadingErrorViewModel = .init(actionToRepeat: loadServerSettings)
    }

    func start() {
        apiClient.createPublisher(for: EpochRequest())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] response in
                self?.startWebsocket(epochVersion: response.epochVersion, epochGeneration: response.epochGeneration)
            }
            .store(in: &cancellables)
    }

    func startWebsocket(epochVersion: Int, epochGeneration: String) {
        apiClient.createWebSocketTask(epochVersion: String(epochVersion), epochGeneration: epochGeneration)
        listenTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await message in self.apiClient.messages() {
                    switch message {
                    case .string(let text):
                        parse(eventData: Data(text.utf8))
                    case .data(let data):
                        print("Received \(data.count) bytes")
                    @unknown default:
                        break
                    }
                }
            } catch {
                print("Receive failed: \(error)")
            }
        }
    }

    func parse(eventData: Data) {
        let decoder = JSONDecoder()
        guard let event = try? decoder.decode(ReceivedEvent.self, from: eventData) else { return }
        switch event.objectType {
        case .message:
            didReceiveMessageEvent(eventData: eventData, action: event.action)
        case .stream:
            didReceiveStreamEvent(eventData: eventData, action: event.action)
        case .topic:
            didReceiveTopicEvent(eventData: eventData, action: event.action)
        case .user:
            didReceiveUserEvent(eventData: eventData, action: event.action)
        case .folder:
            didReceiveFolderEvent(eventData: eventData, action: event.action)
        default:
            break
        }
    }

    func didReceiveMessageEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .updated:
            if let message = try? payload(MessageResponseData.self, data: eventData) {
                updateMessage(message)
                addReferenceMessage(with: message)
            }
        case .created:
            if let message = try? payload(MessageResponseData.self, data: eventData) {
                addMessage(message)
                addReferenceMessage(with: message)
            }
        case .deleted:
            break
        }
    }

    func didReceiveFolderEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .updated, .created:
            if let folder = try? payload(FolderResponseData.self, data: eventData) {
                processFolder(folder)
            }
        case .deleted:
            break
        }
    }

    func didReceiveStreamEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .updated:
            if let stream = try? payload(StreamResponseData.self, data: eventData) {
                updateStream(stream)
            }
        case .created:
            if let stream = try? payload(StreamResponseData.self, data: eventData) {
                addStream(stream)
            }
        case .deleted:
            break
        }
    }

    func didReceiveUserEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .updated:
            if let user = try? payload(UserResponseData.self, data: eventData) {
                updateUser(user)
            }
        case .created:
            if let user = try? payload(UserResponseData.self, data: eventData) {
                addUser(user)
            }
        case .deleted:
            break
        }
    }

    func didReceiveTopicEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .updated:
            if let topic = try? payload(TopicResponseData.self, data: eventData) {
                updateTopic(topic)
            }
        case .created:
            if let topic = try? payload(TopicResponseData.self, data: eventData) {
                addTopic(topic)
            }
        case .deleted:
            break
        }
    }

    func payload<T: Decodable>(_ type: T.Type, data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PayloadBox<T>.self, from: data).payload
    }

    func decryptedMessage(from payload: MessagePayload.E2ee, currentStreamUuid: String) -> String? {
        guard let currentUser = ownUser, let keyData = userProfile.keyData(keyUuid: payload.keyUuid, userUuid: currentUser.uuid, streamUuid: currentStreamUuid), let data = Data(base64Encoded: payload.content) else { return nil }

        do {
            let decryptedMessageData = try decryptMessage(groupKey: keyData, envelope: data, streamUuid: currentStreamUuid, keyUuid: payload.keyUuid)
            return String(data: decryptedMessageData, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private func validKey(_ key: Data) throws {
        guard key.count == keyBytes else {
            throw ChatCryptoError.invalidKey
        }
    }

    let keyBytes = 32
    let tagBytes = 16

    func decryptMessage(
        groupKey: Data,
        envelope: Data,
        streamUuid: String,
        keyUuid: String
    ) throws -> Data {
        try validKey(groupKey)
        let info = try messageInfo(streamUuid: streamUuid, keyUuid: keyUuid)
        guard envelope.count >= keyBytes + tagBytes else {
            throw ChatCryptoError.invalidCiphertext
        }
        let salt = envelope.prefix(keyBytes)
        var messageKey = HkdfSha256.derive(
            ikm: groupKey,
            salt: Data(salt),
            info: info,
            outputByteCount: keyBytes
        )
        defer { messageKey.resetBytes(in: 0..<messageKey.count) }
        do {
            var aad = Data()
            aad.append(info)
            aad.append(salt)
            return try ChaChaAead.decrypt(
                key: SymmetricKey(data: messageKey),
                nonce: Data(count: 12),
                ciphertext: envelope.suffix(from: keyBytes),
                aad: aad
            )
        } catch {
            throw ChatCryptoError.invalidCiphertext
        }
    }

    func messageInfo(streamUuid: String, keyUuid: String) throws -> Data {
        if streamUuid.isEmpty || keyUuid.isEmpty {
            throw ChatCryptoError.invalidContext
        }
        return try contextJson([
            "workspace-chat-crypto-v1",
            "message",
            streamUuid,
            keyUuid,
        ])
    }
}

enum ReceivedEventAction: String, Decodable {
    case updated
    case created
    case deleted
}

enum ReceivedEventObjectType: String, Decodable {
    case message
    case user
    case folder
    case stream
    case topic
    case messageReaction = "message_reaction"
}

struct ReceivedEvent: Decodable {
    let objectType: ReceivedEventObjectType
    let action: ReceivedEventAction

    enum CodingKeys: String, CodingKey {
        case objectType = "object_type"
        case action
    }
}

private struct PayloadBox<T: Decodable>: Decodable {
    let payload: T
}
