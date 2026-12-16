//
//  ChatViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import SwiftData
import Combine
import GiphyUISDK
import CryptoKit

final class ChatViewModel: ObservableObject {

    struct QuotedMessage {
        let message: MessageUIO
        var text: String
    }

    private struct Constants {
        static let pageLimit = 100
    }

    @Published private(set) var model: Chat
    private(set) var apiClient: APIClient
    private(set) var eventHandler: EventHandler
    private var cancellables: Set<AnyCancellable> = []
    @Published var loadingState: LoadingState = .initialized
    @Published var inputText: String = "" {
        didSet {
            selectedQuotedMessage?.text = inputText
        }
    }
    @Published var image: Image? = nil
    @Published var messageToSend: MessageResponseData?
    @Published var jitsiNameItem: JitsiNameItem?
    @Published var streams: [StreamResponseData] = []
    @Published var editingMessage: MessageData?
    @Published var editingMessageBackupText: String?
    @Published var quotedMessages: [QuotedMessage] = []
    @Published var selectedQuotedMessage: QuotedMessage?
    private(set) var onInfoButtonTap: () -> Void
    private(set) var onUserTap: (String) -> Void
    @Published var reportActionResult: LocalizedStringKey?

//    var currentStream: StreamResponseData? {
//        streams.first { $0.uuid == model.streamUuid }
//    }

//    var isOwner: Bool {
//        guard let currentStream else { return false }
//
//        return currentStream.role == "owner"
//    }

    func shouldRequestEncryptionKey(for currentStream: StreamData?) -> Bool {
        guard let currentStream else { return false }

        return eventHandler.shouldRequestEncryptionKey(for: currentStream)
    }

    init(apiClient: APIClient, model: Chat, eventHandler: EventHandler, onInfoButtonTap: @escaping () -> Void, onUserTap: @escaping (String) -> Void) {
        self.apiClient = apiClient
        self.model = model
        self.eventHandler = eventHandler
        self.onInfoButtonTap = onInfoButtonTap
        self.onUserTap = onUserTap
    }

    func onAppear(shouldLoadMessages: Bool) {
        if loadingState == .initialized {
            loadInitialMessages()
        }
    }

    func onEditMessageTapped(_ messageToEdit: MessageData) {
        if editingMessage == nil {
            editingMessageBackupText = inputText
        }
        editingMessage = messageToEdit
        inputText = messageContent(from: MessageUIO(with: messageToEdit)) ?? ""
        quotedMessages.removeAll()
    }

    func onInitialQuoteMessageTapped(_ quotedMessage: MessageData) {
        editingMessage = nil
        editingMessageBackupText = nil
        quotedMessages = [.init(message: .init(with: quotedMessage), text: "")]
    }

    func onAddQuoteMessageTapped(_ quotedMessage: MessageData) {
        quotedMessages.append(.init(message: .init(with: quotedMessage), text: ""))
    }

    func onSendButtonTapped(with currentStream: StreamData?) async {
        if let editingMessage {
            await editMessage(editingMessage, currentStream: currentStream)
        } else {
            await sendNewMessage(with: currentStream)
        }
    }

    func editMessage(_ editedMessage: MessageData, currentStream: StreamData?) async {
        guard let currentStream else { return }

        if currentStream.hasEncryption {
            encryptAndEditMessage(with: inputText, messageUuid: editedMessage.uuid, currentStream: currentStream)
        } else {
            editMessage(messageId: editedMessage.uuid, with: .markdown(.init(kind: .markdown, content: inputText)))
        }
        editingMessage = nil
        editingMessageBackupText = nil
    }

    func sendNewMessage(with currentStream: StreamData?) async {
        var textToSend = ""
        if let image {
            let imageData = try? imageData(
                        from: image,
                        renderSize: CGSize(width: 1024, height: 1024),
                        jpegQuality: 0.85
            )
            if let imageData {
                let imageUploadResponse = try? await apiClient.uploadFile(for: UploadFileRequest(), data: imageData, filename: "file", mimeType: "image/jpeg", streamUuid: model.streamUuid)
                if let imageUploadResponse {
                    textToSend += "![\(imageUploadResponse.name)](urn:image:\(imageUploadResponse.uuid))\n\n"
                }
            }
        }
        if quotedMessages.isEmpty {
            textToSend += inputText
        } else {
            for quotedMessage in quotedMessages {
                let author = quotedMessage.message.authorName ?? String(localized: "User")
                textToSend += "[\(author)](urn:quote:\(quotedMessage.message.uuid))\n\n\(quotedMessage.text)"
            }
        }
        if !textToSend.isEmpty {
            sendMessage(with: textToSend, currentStream: currentStream)
        }
        inputText = ""
        image = nil
        quotedMessages.removeAll()
    }

    func clearEditingMessage() {
        editingMessage = nil
        inputText = editingMessageBackupText ?? ""
        editingMessageBackupText = nil
    }

    func clearQuotedMessage() {
        quotedMessages.removeAll()
        selectedQuotedMessage = nil
    }

    func sendMessage(with text: String, currentStream: StreamData?) {
        guard let currentStream else { return }

        if currentStream.hasEncryption {
            encryptAndSendMessage(with: text, currentStream: currentStream)
        } else {
            sendMessage(with: .markdown(.init(kind: .markdown, content: text)))
        }
    }

    func encryptAndSendMessage(with text: String, currentStream: StreamData?) {
        guard let currentEncryptionKeyUuid = currentStream?.currentEncryptionKeyUuid, let currentStream, let currentUser = eventHandler.ownUser, let keyData = eventHandler.userProfile.keyData(keyUuid: currentEncryptionKeyUuid, userUuid: currentUser.uuid, streamUuid: currentStream.uuid), let data = text.data(using: .utf8) else { return }

        do {
            let encryptedMessage = try encryptMessage(groupKey: keyData, plaintext: data, streamUuid: currentStream.uuid, keyUuid: currentEncryptionKeyUuid)
            sendMessage(with: .e2ee(.init(kind: .e2ee, content: encryptedMessage.base64EncodedString(), keyUuid: currentEncryptionKeyUuid)))
        } catch {
            print("Error")
        }
    }

    func encryptAndEditMessage(with text: String, messageUuid: String, currentStream: StreamData?) {
        guard let currentEncryptionKeyUuid = currentStream?.currentEncryptionKeyUuid, let currentStream, let currentUser = eventHandler.ownUser, let keyData = eventHandler.userProfile.keyData(keyUuid: currentEncryptionKeyUuid, userUuid: currentUser.uuid, streamUuid: currentStream.uuid), let data = text.data(using: .utf8) else { return }

        do {
            let encryptedMessage = try encryptMessage(groupKey: keyData, plaintext: data, streamUuid: currentStream.uuid, keyUuid: currentEncryptionKeyUuid)
            editMessage(messageId: messageUuid, with: .e2ee(.init(kind: .e2ee, content: encryptedMessage.base64EncodedString(), keyUuid: currentEncryptionKeyUuid)))
        } catch {
            print("Error")
        }
    }

    func sendMessage(with payload: MessageResponsePayload) {
        let message = MessageResponseData(uuid: UUID().uuidString.lowercased(),
                                          updatedAt: Date(),
                                          createdAt: Date(),
                                          streamUuid: model.streamUuid,
                                          topicUuid: model.topicUuid,
                                          payload: payload,
                                          isOwn: true,
                                          authorUuid: eventHandler.ownUser?.uuid ?? "",
                                          reactions: [:])
//        eventHandler.addMessageToStreamTopic(message: message)
        apiClient.createPublisher(for: SendMessageRequest(streamUuid: model.streamUuid, topicUuid: model.topicUuid, payload: payload))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] response in
                guard let self else { return }

            }
            .store(in: &cancellables)
    }

    func editMessage(messageId: String, with payload: MessageResponsePayload) {

        apiClient.createPublisher(for: EditMessageRequest(with: messageId, payload: payload))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] response in
                guard let self else { return }

            }
            .store(in: &cancellables)
    }

    func sendEncryptedKeyRequest(with currentStream: StreamData?) {
        guard let currentEncryptionKeyUuid = currentStream?.currentEncryptionKeyUuid else { return }
        let keyRequestPayload = MessageResponsePayload.KeyRequest(kind: .keyRequest, keyUuid: currentEncryptionKeyUuid, deviceId: eventHandler.userProfile.deviceId, deviceName: "iPhone", publicKey: eventHandler.userProfile.chatRequestPublicKey.base64EncodedString())
        sendMessage(with: .keyRequest(keyRequestPayload))
    }

    func sendReject(for requestPayload: MessagePayload.KeyRequest, requestMessageUuid: String) {
        let keyRejectPayload = MessageResponsePayload.KeyReject(kind: .keyReject, keyUuid: requestPayload.keyUuid, requestMessageUuid: requestMessageUuid, senderDeviceId: eventHandler.userProfile.deviceId, recipientDeviceId: requestPayload.deviceId)
        sendMessage(with: .keyReject(keyRejectPayload))
    }

    func sendGrant(for requestPayload: MessagePayload.KeyRequest, requestMessageUuid: String, currentStream: StreamData?) {
        guard let currentStream, let currentUser = eventHandler.ownUser, let keyData = eventHandler.userProfile.keyData(keyUuid: requestPayload.keyUuid, userUuid: currentUser.uuid, streamUuid: currentStream.uuid), let publicKeyData = requestPayload.publicKey.data(using: .utf8), let decodedPublicKeyData = Data(base64Encoded: publicKeyData) else { return }
        do {
            var keyGrantPayload = MessageResponsePayload.KeyGrant(kind: .keyGrant, keyUuid: requestPayload.keyUuid, requestMessageUuid: requestMessageUuid, senderDeviceId: eventHandler.userProfile.deviceId, recipientDeviceId: requestPayload.deviceId, content: "")
            let content = try encryptGroupKeyGrant(groupKey: keyData, recipientPublicKey: decodedPublicKeyData, streamUuid: currentStream.uuid, grantPayload: keyGrantPayload)
            keyGrantPayload.content = content.base64EncodedString()
            sendMessage(with: .keyGrant(keyGrantPayload))
        } catch {
            print(error)
        }
    }

    func quotedText(from message: MessageData) -> String {
        switch message.payload {
        case let .markdown(markdown):
            let textMessageParts = MarkdownPayloadParser.parse(markdown.content).compactMap {
                switch $0 {
                case let .plainText(text: text):
                    return text
                default:
                    return nil
                }
            }
            return textMessageParts.last ?? String(localized: "Message not found")
        case let .e2ee(e2eePayload):
            if let text = decryptedMessage(from: e2eePayload, currentStreamUuid: model.streamUuid) {
                let textMessageParts = MarkdownPayloadParser.parse(text).compactMap {
                    switch $0 {
                    case let .plainText(text: text):
                        return text
                    default:
                        return nil
                    }
                }
                return textMessageParts.last ?? String(localized: "Message not found")
            } else {
                return String(localized: "Encrypted message")
            }
        case .keyRequest:
            return String(localized: "Key requested")
        case .keyGrant:
            return String(localized: "Key request approved")
        case .keyReject:
            return String(localized: "Key request declined")
        case .keyAnnounced:
            return String(localized: "New key installed")
        case .undefined:
            return String(localized: "This version of Workspace doesn’t support this message.")
        }
    }

    func messageContent(from message: MessageUIO) -> String? {
        switch message.payload {
        case let .markdown(markdown):
            return markdown.content
        case let .e2ee(e2eePayload):
            return decryptedMessage(from: e2eePayload, currentStreamUuid: model.streamUuid) ?? String(localized: "Encrypted message")
        default:
            return nil
        }
    }

    func loadInitialMessages() {
        loadMessages()
    }

    func loadMessages() {
        apiClient.createPublisher(for: MessagesRequest(streamUuid: model.streamUuid, topicUuid: model.topicUuid, pageLimit: Constants.pageLimit))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] response in
                guard let self else { return }
                eventHandler.addMessagesWithReferences(response, streamUuid: model.streamUuid, topicUuid: model.topicUuid)
            }
            .store(in: &cancellables)
    }

    func didTapOnCallButton() {
        let generatedCallName = JitsiStyleRoomNameGenerator().generate()
        sendMessage(with: .markdown(.init(kind: .markdown, content: "\(eventHandler.meetUrl)/\(generatedCallName)")))
        jitsiNameItem = .init(jitsiName: generatedCallName)
    }

    func didTapOnCallMessage(with jitsiName: String) {
        jitsiNameItem = .init(jitsiName: jitsiName)
    }

    func keyGrantMessage(for grantMessageData: MessageData, request: MessageData, requestPayload: MessagePayload.KeyRequest) -> String {
        let sender = grantMessageData.author?.displayableName ?? String(localized: "An administrator")
        let recipient = request.author?.displayableName ?? String(localized: "the user")
        return String(localized: "\(sender) sent an encryption key to \(recipient) for \(requestPayload.deviceName).")
    }

    func keyRequestMessage(for payload: MessagePayload.KeyRequest, author: UserData) -> String {
        return String(localized: "\(author.displayableName) requested an encryption key for \(payload.deviceName).")
    }

    func didTapAddReaction(_ emoji: String, messageUuid: String) {
        apiClient.createPublisher(for: AddMessageReactionRequest(with: messageUuid, emojiName: emoji))
            .receive(on: DispatchQueue.main)
            .sink { _ in } receiveValue: { _ in }
            .store(in: &cancellables)
    }

    func wasRequestFulfilled(payload: MessagePayload.KeyRequest, messageUuid: String, streamUuid: String, topicUuid: String) -> Bool {
        let messagesFetchDescriptor = FetchDescriptor<MessageData>(predicate: #Predicate{ message in
            message.stream?.uuid == streamUuid && message.topic?.uuid == topicUuid
        })
        let messages = try? eventHandler.modelContainer.mainContext.fetch(messagesFetchDescriptor)
        if let messages {
            let resultMessages = messages.filter {
                switch $0.payload {
                case let .keyGrant(keyGrant):
                    return keyGrant.requestMessageUuid == messageUuid
                case let .keyReject(keyReject):
                    return keyReject.requestMessageUuid == messageUuid
                default:
                    return false
                }
            }
            return !resultMessages.isEmpty
        } else {
            return false
        }
    }

    func onReportTap(messageUuid: String, reason: ReportRequest.Reason) {
        apiClient.createPublisher(for: ReportRequest(for: .message, entityUuid: messageUuid, reason: reason))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.reportActionResult = "An error occurred. Please try again later."
                }
            } receiveValue: { [weak self] response in
                self?.reportActionResult = "Your report has been sent to the administrator."
            }
            .store(in: &self.cancellables)
    }

    func decryptedMessage(from payload: MessagePayload.E2ee, currentStreamUuid: String) -> String? {
        guard let currentUser = eventHandler.ownUser, let keyData = eventHandler.userProfile.keyData(keyUuid: payload.keyUuid, userUuid: currentUser.uuid, streamUuid: currentStreamUuid), let data = Data(base64Encoded: payload.content) else { return nil }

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

    func encryptMessage(
        groupKey: Data,
        plaintext: Data,
        streamUuid: String,
        keyUuid: String
    ) throws -> Data {
        try validKey(groupKey)
        let info = try messageInfo(streamUuid: streamUuid, keyUuid: keyUuid)
        let salt = randomBytes(keyBytes)
        var messageKey = HkdfSha256.derive(
            ikm: groupKey,
            salt: salt,
            info: info,
            outputByteCount: keyBytes
        )
        defer { messageKey.resetBytes(in: 0..<messageKey.count) }
        do {
            var aad = Data()
            aad.append(info)
            aad.append(salt)
            let ciphertext = try ChaChaAead.encrypt(
                key: SymmetricKey(data: messageKey),
                nonce: Data(count: 12),
                plaintext: plaintext,
                aad: aad
            )
            var envelope = Data()
            envelope.append(salt)
            envelope.append(ciphertext)
            return envelope
        } catch {
            throw ChatCryptoError.unavailable
        }
    }

    func encryptGroupKeyGrant(
            groupKey: Data,
            recipientPublicKey: Data,
            streamUuid: String,
            grantPayload: MessageResponsePayload.KeyGrant
        ) throws -> Data {
            try validKey(groupKey)
            try validKey(recipientPublicKey)
            let info = try grantInfo(streamUuid: streamUuid, context: grantPayload)
            var ephemeralPrivateKey = randomBytes(keyBytes)
            defer { ephemeralPrivateKey.resetBytes(in: 0..<ephemeralPrivateKey.count) }
            do {
                var aad = Data()
                aad.append(info)
                aad.append(UserProfile.grantMagic)
                aad.append(recipientPublicKey)
                let (enc, ciphertext) = try HpkeBase.seal(
                    recipientPublic: recipientPublicKey,
                    ephemeralPrivate: ephemeralPrivateKey,
                    info: info,
                    aad: aad,
                    plaintext: groupKey
                )
                var envelope = Data()
                envelope.append(UserProfile.grantMagic)
                envelope.append(enc)
                envelope.append(ciphertext)
                return envelope
            } catch {
                throw ChatCryptoError.invalidKey
            }
        }

    private func randomBytes(_ count: Int) -> Data {
        var bytes = Data(count: count)
        bytes.withUnsafeMutableBytes { buf in
            guard let base = buf.baseAddress else { return }
            let status = SecRandomCopyBytes(kSecRandomDefault, count, base)
            precondition(status == errSecSuccess)
        }
        return bytes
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

    func grantInfo(streamUuid: String, context: MessageResponsePayload.KeyGrant) throws -> Data {
        let fields = [
            streamUuid,
            context.keyUuid,
            context.requestMessageUuid,
            context.senderDeviceId,
            context.recipientDeviceId,
        ]
        if fields.contains(where: \.isEmpty) {
            throw ChatCryptoError.invalidContext
        }
        return try contextJson([
            "workspace-chat-crypto-v1",
            "grant",
            streamUuid,
            context.keyUuid,
            context.requestMessageUuid,
            context.senderDeviceId,
            context.recipientDeviceId,
        ])
    }

    @MainActor
    private func imageData(
        from image: Image,
        renderSize: CGSize,
        jpegQuality: CGFloat
    ) throws -> Data {
        let renderer = ImageRenderer(
            content: image
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: renderSize.width, height: renderSize.height)
        )
        renderer.scale = UIScreen.main.scale
        guard let uiImage = renderer.uiImage,
              let data = uiImage.jpegData(compressionQuality: jpegQuality) else {
            throw APIError.decoding
        }
        return data
    }
}

struct JitsiStyleRoomNameGenerator {
    private let adjectives = [
        "amber", "brisk", "calm", "clever", "daring", "eager", "fancy", "gentle",
        "jolly", "kind", "lucky", "merry", "nimble", "proud", "quick", "sunny",
        "tidy", "vivid", "witty", "zesty"
    ]
    private let colorsOrQualifiers = [
        "blue", "crimson", "golden", "green", "indigo", "ivory", "jade", "lavender",
        "orange", "pearl", "ruby", "silver", "teal", "violet"
    ]
    private let nouns = [
        "anchor", "badger", "beacon", "comet", "dolphin", "falcon", "forest", "harbor",
        "lantern", "meadow", "otter", "panda", "river", "rocket", "sparrow", "summit",
        "tiger", "valley", "willow", "zephyr"
    ]

    func generate() -> String {
        let adjective = adjectives.randomElement() ?? ""
        let color = colorsOrQualifiers.randomElement() ?? ""
        let noun = nouns.randomElement() ?? ""
        return adjective + color.capitalized + noun.capitalized
    }
}

struct JitsiNameItem: Identifiable {
    let id = UUID()
    let jitsiName: String
}

enum HkdfSha256 {
    /// RFC 5869 HKDF-SHA256 (not the HPKE labeled Extract/Expand).
    static func derive(ikm: Data, salt: Data, info: Data, outputByteCount: Int) -> Data {
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm),
            salt: salt,
            info: info,
            outputByteCount: outputByteCount
        )
        return key.withUnsafeBytes { Data($0) }
    }
}
