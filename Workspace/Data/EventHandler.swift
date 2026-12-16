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
    let serverConfig: ServerConfig
    let modelContainer: ModelContainer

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

    private var websocketTask: URLSessionWebSocketTask?
    private var listenTask: Task<Void, Never>?
    private var heartbitTimer: Timer?
    var latestEpochVersion: Int?
    var latestEpochGeneration: String?

    init(apiClient: APIClient, userProfile: UserProfile, serverConfig: ServerConfig) {
        self.apiClient = apiClient
        self.userProfile = userProfile
        self.serverConfig = serverConfig

        modelContainer = EventHandler.makeContainer(for: serverConfig.userUuid!)

        sendPushNotificationTokenIfAble()

        NotificationCenter.default.addObserver(self, selector: #selector(sendPushNotificationTokenIfAble), name: .newApnsToken, object: nil)
    }

    private static func makeContainer(for userUuid: String) -> ModelContainer {
        let schema = Schema([
            EncryptedChatKey.self,
            MessageData.self,
            StreamData.self,
            TopicData.self,
            UserData.self,
            DraftData.self,
            FolderData.self,
            FolderItemData.self,
            ReferenceMessageData.self,
            MessageReactionData.self,
            StreamBindingData.self,
        ])
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        let url = support.appendingPathComponent("User-\(userUuid).store")

        let config = ModelConfiguration(
            "User-\(userUuid)",
            schema: schema,
            url: url
        )
        do {
            return try ModelContainer(
                for: schema,
                configurations: config
            )
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    @objc func sendPushNotificationTokenIfAble() {
        guard let publicKey = KeychainService.apnsPublicKey(with: serverConfig.apnsKeyUuid) else { return }

        if userProfile.accessToken(for: serverConfig.uuid) != nil, let pushToken = PushTokenRepository.shared.getToken() {
            let encryption = SendApnsTokenRequest.Encryption(keyUuid: serverConfig.apnsKeyUuid, publicKey: publicKey.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_"))
            apiClient.createPublisher(for: SendApnsTokenRequest(deviceUuid: userProfile.deviceId, token: pushToken, encryption: encryption), serverUuid: serverConfig.uuid)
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
        apiClient.createPublisher(for: ServerSettingsRequest(with: serverConfig.baseUrl ?? ""), serverUuid: serverConfig.uuid)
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
        apiClient.createPublisher(for: OwnUserRequest(), serverUuid: serverConfig.uuid)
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
        Publishers.Zip4(apiClient.createPublisher(for: UsersRequest(), serverUuid: serverConfig.uuid), apiClient.createPublisher(for: StreamsRequest(), serverUuid: serverConfig.uuid), apiClient.createPublisher(for: TopicsRequest(), serverUuid: serverConfig.uuid), apiClient.createPublisher(for: StreamBindingsRequest(), serverUuid: serverConfig.uuid))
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
        Publishers.Zip3(apiClient.createPublisher(for: MessageReactionsRequest(userUuid: ownUser.uuid), serverUuid: serverConfig.uuid), apiClient.createPublisher(for: DraftsRequest(), serverUuid: serverConfig.uuid), apiClient.createPublisher(for: FoldersRequest(), serverUuid: serverConfig.uuid))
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
        apiClient.createPublisher(for: MessagesByIdsRequest(messageIds: batch), serverUuid: serverConfig.uuid)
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
                    self.finishInitialLoading(with: updatedData)
                }
            }
            .store(in: &cancellables)
    }

    private func finishInitialLoading(with initialData: InitialLoadingData) {
        Task { [weak self] in
            guard let self else { return }
            do {
                try await setInitialData(initialData)
                loadingState = .loaded
                start()
            } catch is CancellationError {
                loadingState = .initialized
            } catch {
                initialLoadingFailed()
            }
        }
    }

    func setInitialData(_ initialData: InitialLoadingData) async throws {
        let serverUuid = serverConfig.uuid
        let projectUuid = serverConfig.projectUuid
        let clock = ContinuousClock()
        let timeSlice: Duration = .milliseconds(12)
        var deadline = clock.now + timeSlice
        var recordsSinceSave = 0

        func keepImportResponsive() async throws {
            // Keep individual SwiftData saves short as the snapshot grows.
            if recordsSinceSave == 100 {
                try modelContainer.mainContext.save()
                recordsSinceSave = 0
            }
            recordsSinceSave += 1
            guard clock.now >= deadline else { return }
            // Suspend long enough for the main run loop to process touch and display events.
            try await Task.sleep(for: .milliseconds(2))
            guard serverConfig.uuid == serverUuid,
                  serverConfig.projectUuid == projectUuid else {
                throw CancellationError()
            }
            deadline = clock.now + timeSlice
        }

        for newUserResponseData in initialData.users {
            try await keepImportResponsive()
            let userUuid = newUserResponseData.uuid
            let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                user.uuid == userUuid
            })
            let users = try modelContainer.mainContext.fetch(userFetchDescriptor)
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
                modelContainer.mainContext.insert(newUserData)
            }
        }

        for newStreamResponseData in initialData.streams {
            try await keepImportResponsive()
            let streamUuid = newStreamResponseData.uuid
            let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                stream.uuid == streamUuid
            })
            let streams = try modelContainer.mainContext.fetch(streamFetchDescriptor)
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
                    let users = try? modelContainer.mainContext.fetch(userFetchDescriptor)
                    let directUser = users?.first
                    if let directUser {
                        newStreamData.directUser = directUser
                    }
                }
                modelContainer.mainContext.insert(newStreamData)
            }
        }

        for newTopicResponseData in initialData.topics {
            try await keepImportResponsive()
            let topicUuid = newTopicResponseData.uuid
            let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                topic.uuid == topicUuid
            })
            let topic = try modelContainer.mainContext.fetch(topicFetchDescriptor).first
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
                let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
                let stream = streams?.first
                if let stream {
                    let newTopicData = TopicData(from: newTopicResponseData, stream: stream)
                    modelContainer.mainContext.insert(newTopicData)
                }
            }
        }

        try modelContainer.mainContext.save()
        recordsSinceSave = 0

        for newMessageResponseData in initialData.messages {
            try await keepImportResponsive()
            addReferenceMessage(with: newMessageResponseData)
        }

        for newStreamBindingResponseData in initialData.streamBindings {
            try await keepImportResponsive()
            let streamBindingUuid = newStreamBindingResponseData.uuid
            let streamBindingFetchDescriptor = FetchDescriptor<StreamBindingData>(predicate: #Predicate{ streamBinding in
                streamBinding.uuid == streamBindingUuid
            })
            let streamBindings = try modelContainer.mainContext.fetch(streamBindingFetchDescriptor)
            let streamBinding = streamBindings.first
            if let streamBinding {
                streamBinding.role = newStreamBindingResponseData.role
            } else {
                let streamUuid = newStreamBindingResponseData.streamUuid
                let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
                    stream.uuid == streamUuid
                })
                let streams = try modelContainer.mainContext.fetch(streamFetchDescriptor)

                let stream = streams.first

                let userUuid = newStreamBindingResponseData.userUuid
                let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                    user.uuid == userUuid
                })
                let users = try modelContainer.mainContext.fetch(userFetchDescriptor)
                let user = users.first

                if let stream, let user {
                    let newStreamBindingData = StreamBindingData(uuid: newStreamBindingResponseData.uuid, role: newStreamBindingResponseData.role, stream: stream, user: user)
                    modelContainer.mainContext.insert(newStreamBindingData)
                }
            }
        }

        for newMessageReactionResponseData in initialData.messageReactions {
            try await keepImportResponsive()
            let messageReactionUuid = newMessageReactionResponseData.uuid
            let messageReactionFetchDescriptor = FetchDescriptor<MessageReactionData>(predicate: #Predicate{ messageReaction in
                messageReaction.uuid == messageReactionUuid
            })
            let messageReactions = try modelContainer.mainContext.fetch(messageReactionFetchDescriptor)
            let messageReaction = messageReactions.first
            if messageReaction == nil {
                let userUuid = newMessageReactionResponseData.userUuid
                let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                    user.uuid == userUuid
                })
                let users = try modelContainer.mainContext.fetch(userFetchDescriptor)
                let user = users.first

                if let user {
                    let newMessageReactionData = MessageReactionData(with: newMessageReactionResponseData, user: user)
                    modelContainer.mainContext.insert(newMessageReactionData)
                }
            }
        }

        for folderResponseData in initialData.folders {
            try await keepImportResponsive()
            processFolder(folderResponseData)
        }

        for newDraftResponseData in initialData.drafts {
            try await keepImportResponsive()
            let draftUuid = newDraftResponseData.uuid
            let draftFetchDescriptor = FetchDescriptor<DraftData>(predicate: #Predicate{ draft in
                draft.uuid == draftUuid
            })
            let drafts = try modelContainer.mainContext.fetch(draftFetchDescriptor)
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
                let streams = try modelContainer.mainContext.fetch(streamFetchDescriptor)
                let stream = streams.first

                let topicUuid = newDraftResponseData.topicUuid
                let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                    topic.uuid == topicUuid
                })
                let topic = try modelContainer.mainContext.fetch(topicFetchDescriptor).first

                if let stream, let topic {
                    let newDraft = DraftData(with: newDraftResponseData, stream: stream, topic: topic)
                    modelContainer.mainContext.insert(newDraft)
                }
            }
        }

        try modelContainer.mainContext.save()
    }

    func addReferenceMessage(with newMessageResponseData: MessageResponseData) {
        let messageUuid = newMessageResponseData.uuid
        let messageFetchDescriptor = FetchDescriptor<ReferenceMessageData>(predicate: #Predicate{ message in
            message.uuid == messageUuid
        })
        do {
            let messages = try modelContainer.mainContext.fetch(messageFetchDescriptor)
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
                let streams = try modelContainer.mainContext.fetch(streamFetchDescriptor)
                let stream = streams.first

                let topicUuid = newMessageResponseData.topicUuid
                let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
                    topic.uuid == topicUuid
                })
                let topic = try modelContainer.mainContext.fetch(topicFetchDescriptor).first

                let userUuid = newMessageResponseData.authorUuid
                let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
                    user.uuid == userUuid
                })
                let users = try modelContainer.mainContext.fetch(userFetchDescriptor)
                let author = users.first

                if let stream, let topic, let author {
                    let newMessage = ReferenceMessageData(with: newMessageResponseData, stream: stream, topic: topic, author: author)
                    modelContainer.mainContext.insert(newMessage)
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
        let users = try? modelContainer.mainContext.fetch(userFetchDescriptor)
        let user = users?.first
        if let user {
            let messageReactionData = MessageReactionData(with: messageReaction, user: user)
            modelContainer.mainContext.insert(messageReactionData)
            try? modelContainer.mainContext.save()
        }
    }

    func deleteMessageReaction(_ messageReaction: DeleteMessageReactionData) {
        let messageReactionUuid = messageReaction.uuid
        let messageReactionFetchDescriptor = FetchDescriptor<MessageReactionData>(predicate: #Predicate{ messageReaction in
            messageReaction.uuid == messageReactionUuid
        })
        let messageReactions = try? modelContainer.mainContext.fetch(messageReactionFetchDescriptor)
        let messageReactionData = messageReactions?.first
        if let messageReactionData {
            modelContainer.mainContext.delete(messageReactionData)
            try? modelContainer.mainContext.save()
        }
    }

    func setInitialUsers(_ users: [UserResponseData]) {
        for userResponse in users {
            let user = UserData(with: userResponse)
            modelContainer.mainContext.insert(user)
        }
    }

    func addUser(_ userResponse: UserResponseData) {
        let user = UserData(with: userResponse)
        modelContainer.mainContext.insert(user)
    }

    func updateUser(_ userResponse: UserResponseData) {
        let user = UserData(with: userResponse)
        modelContainer.mainContext.insert(user)
        try? modelContainer.mainContext.save()
    }

    func processFolder(_ folderResponseData: FolderResponseData) {
        let folderUuid = folderResponseData.uuid
        let folderFetchDescriptor = FetchDescriptor<FolderData>(predicate: #Predicate{ folder in
            folder.uuid == folderUuid
        })
        let folders = try? modelContainer.mainContext.fetch(folderFetchDescriptor)
        let folder = folders?.first
        if let folder {
            updateFolder(folder, with: folderResponseData)
        } else {
            addFolder(folderResponseData)
        }
    }

    func addFolder(_ folderResponseData: FolderResponseData) {
        let folderData = FolderData(with: folderResponseData)
        modelContainer.mainContext.insert(folderData)
        if let folderItems = folderResponseData.folderItems {
            for folderItem in folderItems {
                processFolderItem(folderItem, for: folderData)
            }
        }
    }

    func updateFolder(_ folderData: FolderData, with folderResponseData: FolderResponseData) {
        folderData.unreadCount = folderResponseData.unreadCount
        if let folderItems = folderResponseData.folderItems {
            for folderItem in folderItems {
                processFolderItem(folderItem, for: folderData)
            }
        }
    }

    func processFolderItem(_ folderItemResponseData: FolderItem, for folder: FolderData) {
        let folderItemUuid = folderItemResponseData.uuid
        let folderItemFetchDescriptor = FetchDescriptor<FolderItemData>(predicate: #Predicate{ folderItem in
            folderItem.uuid == folderItemUuid
        })
        let folderItems = try? modelContainer.mainContext.fetch(folderItemFetchDescriptor)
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
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        if let stream {
            let folderItemData = FolderItemData(with: folderItemResponseData, stream: stream, folder: folder)
            modelContainer.mainContext.insert(folderItemData)
        }
    }

    func updateFolderItem(_ folderItemData: FolderItemData, with folderItemResponseData: FolderItem) {
        folderItemData.unreadCount = folderItemResponseData.unreadCount
    }

    func setInitialStreams(_ streams: [StreamResponseData]) {
        for streamResponse in streams {
            let stream = StreamData(from: streamResponse)
            modelContainer.mainContext.insert(stream)
            try? modelContainer.mainContext.save()
        }
    }

    func addStream(_ streamResponse: StreamResponseData) {
        let stream = StreamData(from: streamResponse)
        modelContainer.mainContext.insert(stream)
    }

    func updateStream(_ streamResponse: StreamResponseData) {
        let stream = StreamData(from: streamResponse)
        modelContainer.mainContext.insert(stream)
        try? modelContainer.mainContext.save()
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
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        if let stream {
            let topic = TopicData(from: topicResponse, stream: stream)
            modelContainer.mainContext.insert(topic)
            try? modelContainer.mainContext.save()
        }
    }

    func updateTopic(_ topicResponse: TopicResponseData) {
        let topicUuid = topicResponse.uuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? modelContainer.mainContext.fetch(topicFetchDescriptor).first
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
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = draftResponseData.topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? modelContainer.mainContext.fetch(topicFetchDescriptor).first
        if let stream, let topic {
            let draft = DraftData(with: draftResponseData, stream: stream, topic: topic)

            modelContainer.mainContext.insert(draft)


            try? modelContainer.mainContext.save()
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
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let userUuid = bindingResponseData.userUuid
        let userFetchDescriptor = FetchDescriptor<UserData>(predicate: #Predicate{ user in
            user.uuid == userUuid
        })
        let users = try? modelContainer.mainContext.fetch(userFetchDescriptor)
        let user = users?.first
        if let stream, let user {
            let streamBindingData = StreamBindingData(uuid: bindingResponseData.uuid, role: bindingResponseData.role, stream: stream, user: user)

            modelContainer.mainContext.insert(streamBindingData)


            try? modelContainer.mainContext.save()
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

    func addMessagesWithReferences(_ page: [MessageResponseData], streamUuid: String, topicUuid: String) {
        do {
            let messagesDescriptor = FetchDescriptor<MessageData>(predicate: #Predicate { message in
                message.stream?.uuid == streamUuid && message.topic?.uuid == topicUuid
            })
            let messages = try modelContainer.mainContext.fetch(messagesDescriptor)
            let savedMessageDates = Dictionary(messages.map { ($0.uuid, $0.updatedAt) }, uniquingKeysWith: max)
            let changedMessages = page.filter { savedMessageDates[$0.uuid] != $0.updatedAt }
            if !changedMessages.isEmpty {
                addMessages(changedMessages, streamUuid: streamUuid, topicUuid: topicUuid)
            }

            let referenceDescriptor = FetchDescriptor<ReferenceMessageData>(predicate: #Predicate { message in
                message.stream?.uuid == streamUuid && message.topic?.uuid == topicUuid
            })
            let references = try modelContainer.mainContext.fetch(referenceDescriptor)
            let knownMessageIds = Set(savedMessageDates.keys).union(page.map(\.uuid)).union(references.map(\.uuid))
            loadMissingReferences(from: page, excluding: knownMessageIds, streamUuid: streamUuid, topicUuid: topicUuid)
        } catch {
            print(error)
        }
    }

    private func loadMissingReferences(
        from messages: [MessageResponseData],
        excluding knownMessageIds: Set<String>,
        streamUuid: String,
        topicUuid: String
    ) {
        let missingIds = Set(referenceMessageIds(for: messages, streamUuid: streamUuid)).subtracting(knownMessageIds)
        guard !missingIds.isEmpty else { return }
        let serverUuid = serverConfig.uuid
        let projectUuid = serverConfig.projectUuid

        apiClient.createPublisher(for: MessagesByIdsRequest(messageIds: missingIds.sorted()), serverUuid: serverConfig.uuid)
            .receive(on: DispatchQueue.main)
            .sink { _ in } receiveValue: { [weak self] response in
                guard let self,
                      serverConfig.uuid == serverUuid,
                      serverConfig.projectUuid == projectUuid else { return }

                // Keep quotes in the same conversation cache as the visible page.
                let fetchedReferences = response.filter { missingIds.contains($0.uuid) }
                do {
                    let streamDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate { $0.uuid == streamUuid })
                    let topicDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate { $0.uuid == topicUuid })
                    guard let stream = try modelContainer.mainContext.fetch(streamDescriptor).first,
                          let topic = try modelContainer.mainContext.fetch(topicDescriptor).first else { return }
                    let users = try modelContainer.mainContext.fetch(FetchDescriptor<UserData>())
                    let usersById = Dictionary(users.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
                    for reference in fetchedReferences {
                        if let author = usersById[reference.authorUuid] {
                            modelContainer.mainContext.insert(ReferenceMessageData(with: reference, stream: stream, topic: topic, author: author))
                        }
                    }
                    loadMissingReferences(from: fetchedReferences, excluding: knownMessageIds.union(missingIds),
                                          streamUuid: streamUuid, topicUuid: topicUuid)
                } catch {
                    print(error)
                }
            }
            .store(in: &cancellables)
    }

    func addMessages(_ messageResponseDataArray: [MessageResponseData], streamUuid: String, topicUuid: String) {

        let streamUuid = streamUuid
        let streamFetchDescriptor = FetchDescriptor<StreamData>(predicate: #Predicate{ stream in
            stream.uuid == streamUuid
        })
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? modelContainer.mainContext.fetch(topicFetchDescriptor).first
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
            let users = try modelContainer.mainContext.fetch(userFetchDescriptor)
            let author = users.first
            let messageUuid = messageResponseData.uuid
            let messageFetchDescriptor = FetchDescriptor<MessageData>(predicate: #Predicate{ message in
                message.uuid == messageUuid
            })
            let messages = try modelContainer.mainContext.fetch(messageFetchDescriptor)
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
                    modelContainer.mainContext.insert(newMessage)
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
        let streams = try? modelContainer.mainContext.fetch(streamFetchDescriptor)
        let stream = streams?.first
        let topicUuid = messageResponseData.topicUuid
        let topicFetchDescriptor = FetchDescriptor<TopicData>(predicate: #Predicate{ topic in
            topic.uuid == topicUuid
        })
        let topic = try? modelContainer.mainContext.fetch(topicFetchDescriptor).first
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
        apiClient.createPublisher(for: EpochRequest(), serverUuid: serverConfig.uuid)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] response in
                self?.latestEpochVersion = response.epochVersion
                self?.latestEpochGeneration = response.epochGeneration
                self?.startWebsocket(epochVersion: response.epochVersion, epochGeneration: response.epochGeneration)
            }
            .store(in: &cancellables)
    }

    func startWebsocket(epochVersion: Int, epochGeneration: String) {
        websocketTask = apiClient.createWebSocketTask(epochVersion: String(epochVersion), epochGeneration: epochGeneration, serverUuid: serverConfig.uuid)
        websocketTask?.resume()
        listenTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await message in self.messages() {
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
        heartbitTimer?.invalidate()
        heartbitTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true, block: { [weak self] _ in
            self?.checkWebsocketStatus()
        })
    }

    private func messages() -> AsyncThrowingStream<URLSessionWebSocketTask.Message, Error> {
        AsyncThrowingStream { continuation in
            guard let websocketTask else {
                continuation.finish()
                return
            }
            @Sendable func receiveNext() {
                websocketTask.receive { result in
                    switch result {
                    case .success(let message):
                        continuation.yield(message)
                        receiveNext()
                    case .failure(let error):
                        continuation.finish(throwing: error)
                    }
                }
            }
            receiveNext()
        }
    }

    private func checkWebsocketStatus() {
        guard let websocketTask else {
            start()
            return
        }

        switch websocketTask.state {
        case .running:
            apiClient.createPublisher(for: EpochRequest(), serverUuid: serverConfig.uuid)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] completion in
                    if case let .failure(error) = completion {
                        // Error
                    }
                } receiveValue: { [weak self] response in
                    guard let self else { return }

                    if self.latestEpochVersion != response.epochVersion || self.latestEpochGeneration != response.epochGeneration {
                        self.latestEpochVersion = response.epochVersion
                        self.latestEpochGeneration = response.epochGeneration
                        websocketTask.cancel()
                        self.startWebsocket(epochVersion: response.epochVersion, epochGeneration: response.epochGeneration)
                    }
                }
                .store(in: &cancellables)
        case .suspended, .canceling, .completed:
            websocketTask.cancel()
            start()
        @unknown default:
            start()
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
        case .messageReaction:
            didReceiveMessageReactionEvent(eventData: eventData, action: event.action)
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

    func didReceiveMessageReactionEvent(eventData: Data, action: ReceivedEventAction) {
        switch action {
        case .created:
            if let messageReaction = try? payload(MessageReactionResponseData.self, data: eventData) {
                addMessageReaction(messageReaction)
            }
        case .deleted:
            if let messageReactionToDelete = try? payload(DeleteMessageReactionData.self, data: eventData) {
                deleteMessageReaction(messageReactionToDelete)
            }
        default:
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
    let epochVersion: Int
    let epochGeneration: String

    enum CodingKeys: String, CodingKey {
        case objectType = "object_type"
        case action
        case epochVersion = "epoch_version"
        case epochGeneration = "epoch_generation"
    }
}

private struct PayloadBox<T: Decodable>: Decodable {
    let payload: T
}
