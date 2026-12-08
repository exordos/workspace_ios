import Combine
import Foundation
import SwiftData
import Testing
@testable import Workspace

struct ChatPageImportTests {
    @MainActor
    @Test
    func savesVisibleMessagesWhileOnlyMissingQuotesAreRequested() async throws {
        let schema = Schema([
            ServerConfig.self, EncryptedChatKey.self, MessageData.self, StreamData.self,
            TopicData.self, UserData.self, DraftData.self, FolderData.self, FolderItemData.self,
            ReferenceMessageData.self, MessageReactionData.self, StreamBindingData.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext
        let profile = UserProfile(context: context)
        let client = QuoteClient()
        let handler = EventHandler(apiClient: client, userProfile: profile)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let user = UserData(with: UserResponseData(avatar: "", email: nil, firstName: nil, lastName: nil,
                                                   uuid: "member", status: "active", statusEmoji: nil,
                                                   statusText: nil, username: "member"))
        let stream = StreamData(from: StreamResponseData(
            uuid: "channel", unreadCount: 0, activeUnreadCount: 0, passiveUnreadCount: 0,
            name: "Planning", isPrivate: false, color: 0, hasEncryption: false, isArchived: false,
            currentEncryptionKeyUuid: nil, lastMessageUuid: nil, lastMessage: nil,
            directUserUuid: nil, directUser: nil, defaultTopicUuid: nil, notificationMode: "default",
            role: "member", avatar: nil
        ))
        let topic = TopicData(from: TopicResponseData(
            uuid: "topic", streamUuid: stream.uuid, unreadCount: 0, activeUnreadCount: 0, name: "Updates",
            isDone: false, isDefault: false, color: 0, updatedAt: date, lastMessageUuid: nil,
            lastMessage: nil, notificationMode: .default
        ), stream: stream)
        context.insert(user)
        context.insert(stream)
        context.insert(topic)
        try context.save()

        let missing = "a18f920b-23de-4598-8ce9-238ebf153184"
        let inPage = "32bef158-d0a4-4a14-8d55-7a40112c39b0"
        let quotedText = "[Member](urn:quote:\(missing)) [Member](urn:quote:\(inPage)) [Member](urn:quote:\(missing))"
        let message = MessageResponseData(
            uuid: "visible", updatedAt: date, createdAt: date, streamUuid: stream.uuid,
            topicUuid: topic.uuid, payload: .markdown(.init(kind: .markdown, content: quotedText)),
            isOwn: false, authorUuid: user.uuid, reactions: [:], author: nil
        )
        let inline = MessageResponseData(
            uuid: inPage, updatedAt: date, createdAt: date, streamUuid: stream.uuid,
            topicUuid: topic.uuid, payload: .markdown(.init(kind: .markdown, content: "Earlier message")),
            isOwn: false, authorUuid: user.uuid, reactions: [:], author: nil
        )

        handler.addMessagesWithReferences([message, inline], streamUuid: stream.uuid, topicUuid: topic.uuid)

        #expect(try context.fetchCount(FetchDescriptor<MessageData>()) == 2)
        try #require(client.requests == [[missing]])

        let nested = "09ae9544-899e-4e8f-a5e7-71030ff8bd72"
        let reference = MessageResponseData(
            uuid: missing, updatedAt: date, createdAt: date, streamUuid: stream.uuid, topicUuid: topic.uuid,
            payload: .markdown(.init(kind: .markdown, content: "[Member](urn:quote:\(nested))")),
            isOwn: false, authorUuid: user.uuid, reactions: [:], author: nil
        )
        client.responses[0].send([reference])
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(try context.fetchCount(FetchDescriptor<ReferenceMessageData>()) == 1)
        try #require(client.requests == [[missing], [nested]])

        let nestedReference = MessageResponseData(
            uuid: nested, updatedAt: date, createdAt: date, streamUuid: stream.uuid, topicUuid: topic.uuid,
            payload: .markdown(.init(kind: .markdown, content: "[Member](urn:quote:\(missing))")),
            isOwn: false, authorUuid: user.uuid, reactions: [:], author: nil
        )
        client.responses[1].send([nestedReference])
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(try context.fetchCount(FetchDescriptor<ReferenceMessageData>()) == 2)
        #expect(client.requests == [[missing], [nested]])
    }
}

private final class QuoteClient: APIClient {
    private(set) var responses: [PassthroughSubject<[MessageResponseData], Error>] = []
    private(set) var requests: [[String]] = []
    var authorizationHeaders: [String: String] { [:] }

    func createPublisher<T: APIRequest>(for request: T) -> AnyPublisher<T.Response, Error> {
        guard let request = request as? MessagesByIdsRequest else { return Empty().eraseToAnyPublisher() }
        requests.append(request.uuid)
        let response = PassthroughSubject<[MessageResponseData], Error>()
        responses.append(response)
        return response.compactMap { $0 as? T.Response }.eraseToAnyPublisher()
    }

    func addBaseUrl(to relativeUrl: String) -> String { relativeUrl }
    func addHeaders(to request: URLRequest) -> URLRequest { request }

    func uploadFile<T: APIRequest>(for request: T, data: Data, filename: String, mimeType: String,
                                  streamUuid: String?) async throws -> T.Response {
        throw URLError(.notConnectedToInternet)
    }

    func createWebSocketTask(epochVersion: String, epochGeneration: String) {}

    func messages() -> AsyncThrowingStream<URLSessionWebSocketTask.Message, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}
