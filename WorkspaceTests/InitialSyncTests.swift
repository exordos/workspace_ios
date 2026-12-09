import Combine
import Foundation
import SwiftData
import Testing
@testable import Workspace

struct InitialSyncTests {
    @MainActor
    @Test
    func largeImportLetsMainActorHandleOtherWork() async throws {
        let schema = Schema([
            ServerConfig.self, EncryptedChatKey.self, MessageData.self, StreamData.self,
            TopicData.self, UserData.self, DraftData.self, FolderData.self, FolderItemData.self,
            ReferenceMessageData.self, MessageReactionData.self, StreamBindingData.self,
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext
        let handler = EventHandler(apiClient: OfflineClient(), userProfile: UserProfile(context: context))
        let initialData = makeSnapshot(topicCount: 1_043)

        let clock = ContinuousClock()
        var lastInteraction = clock.now
        var longestGap: Duration = .zero
        var interactions = 0
        let interaction = Task { @MainActor in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .milliseconds(16))
                } catch {
                    return
                }
                let now = clock.now
                longestGap = max(longestGap, lastInteraction.duration(to: now))
                lastInteraction = now
                interactions += 1
            }
        }
        defer { interaction.cancel() }
        try await handler.setInitialData(initialData)
        longestGap = max(longestGap, lastInteraction.duration(to: clock.now))
        interaction.cancel()
        await interaction.value
        #expect(interactions > 0)
        #expect(longestGap < .milliseconds(500))

        #expect(try context.fetchCount(FetchDescriptor<TopicData>()) == initialData.topics.count)
        #expect(try context.fetchCount(FetchDescriptor<ReferenceMessageData>()) == initialData.messages.count)
        let reference = try #require(context.fetch(FetchDescriptor<ReferenceMessageData>()).first)
        #expect(reference.stream?.uuid == initialData.streams[0].uuid)
        #expect(reference.author?.uuid == initialData.users[0].uuid)
        #expect(reference.topic != nil)
    }

    private func makeSnapshot(topicCount: Int) -> EventHandler.InitialLoadingData {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let user = UserResponseData(avatar: "", email: nil, firstName: nil, lastName: nil,
                                    uuid: "member", status: "active", statusEmoji: nil,
                                    statusText: nil, username: "member")
        let stream = StreamResponseData(
            uuid: "channel", unreadCount: 0, activeUnreadCount: 0, passiveUnreadCount: 0,
            name: "Planning", isPrivate: false, color: 0, hasEncryption: false,
            isArchived: false, currentEncryptionKeyUuid: nil, lastMessageUuid: nil,
            lastMessage: nil, directUserUuid: nil, directUser: nil, defaultTopicUuid: nil,
            notificationMode: "default", role: "member", avatar: nil
        )
        let topics = (0..<topicCount).map { index in
            TopicResponseData(
                uuid: "topic-\(index)", streamUuid: stream.uuid, unreadCount: 0, activeUnreadCount: 0,
                name: "Topic \(index)", isDone: false, isDefault: false, color: 0, updatedAt: date,
                lastMessageUuid: "message-\(index)", lastMessage: nil, notificationMode: .default
            )
        }
        let messages = topics.enumerated().map { index, topic in
            MessageResponseData(
                uuid: "message-\(index)", updatedAt: date, createdAt: date, streamUuid: stream.uuid,
                topicUuid: topic.uuid, payload: .markdown(.init(kind: .markdown, content: "Update")),
                isOwn: false, authorUuid: user.uuid, reactions: [:], author: nil
            )
        }
        return .init(streams: [stream], topics: topics, streamBindings: [], users: [user],
                     folders: [], drafts: [], messageReactions: [], messages: messages)
    }
}

private struct OfflineClient: APIClient {
    var authorizationHeaders: [String: String] { [:] }

    func createPublisher<T: APIRequest>(for request: T) -> AnyPublisher<T.Response, Error> {
        Empty().eraseToAnyPublisher()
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
