//
//  ChatChannelsViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import FirebaseMessaging

final class ChatChannelsViewModel: ObservableObject {

    @Published private(set) var model: ChatChannels
    @Published var loadingState: LoadingState = .initialized
    @Published var folders: [FolderResponseData] = []
    @Published var currentlySelectedFolder: FolderData?
    private(set) var apiClient: APIClient
    let userProfile: UserProfile
    var eventHandler: EventHandler
    @Published var selectedStream: StreamData?
    @Published var poolMessages: [MessageResponseData] = []
    @Published var streamTopics: [String: [TopicResponseData]] = [:]
    @Published var streamBindings: [String: [StreamBindingResponseData]] = [:]
    @Published var errorViewModel: ScreenErrorViewModel?
    var selectedChatViewModel: ChatViewModel?
    @Published var path = NavigationPath()
    @Published var reportActionResult: LocalizedStringKey?


    private var cancellables: Set<AnyCancellable> = []

    init(apiClient: APIClient, model: ChatChannels, userProfile: UserProfile, eventHandler: EventHandler) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
        self.eventHandler = eventHandler

        subscribeToEvents()
    }

    func onAppear() {
        if loadingState == .initialized {
//            eventHandler.loadServerSettings()
            //            if let token = Messaging.messaging().fcmToken {
            //                apiClient.createPublisher(for: SendFcmTokenRequest(token: "workspace:apple:\(token)"))
            //                    .receive(on: DispatchQueue.main)
            //                    .sink { _ in
            //                    } receiveValue: { _ in
            //                    }
            //                    .store(in: &cancellables)
            //            }
        }
    }

    func saveChatViewModel(streamUuid: String, topicUuid: String, isDirectMessages: Bool) {
        let model = Chat(streamUuid: streamUuid, topicUuid: topicUuid)
        let viewModel = ChatViewModel(apiClient: WorkspaceAPIClient.current, model: model, eventHandler: eventHandler, onInfoButtonTap: { [weak self] in self?.onChatInfoButtonTap (streamUuid: streamUuid, topicUuid: topicUuid) }, onUserTap: onChatUserTap)
        selectedChatViewModel = viewModel
    }

    func onChatInfoButtonTap(streamUuid: String, topicUuid: String) {
        path.append(ChatNavigationDestination.streamInfo(streamUuid, topicUuid))
    }

    func onChatUserTap(userUuid: String) {

    }

    func onReportTap(_ entity: ReportRequest.Entity, entityUuid: String, reason: ReportRequest.Reason) {
        apiClient.createPublisher(for: ReportRequest(for: entity, entityUuid: entityUuid, reason: reason))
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

    func subscribeToEvents() {
        eventHandler.loadingStatePublisher
            .assign(to: &$loadingState)

        eventHandler.initialLoadingErrorPublisher
            .assign(to: &$errorViewModel)
    }

    func setNextNotificationMode(for topic: TopicData) {
        let nextNotificationMode: TopicNotificationMode = switch topic.notificationMode {
        case .mute:
                .default
        case .default:
                .follow
        case .follow:
                .unmute
        case .unmute:
                .mute
        }
        setTopicNotificationMode(topicUuid: topic.uuid, notificationMode: nextNotificationMode.rawValue)
    }

    func setTopicNotificationMode(topicUuid: String, notificationMode: String) {
        apiClient.createPublisher(for: UpdateTopicNotificationModeRequest(topicUuid: topicUuid, notificationMode: notificationMode))
            .receive(on: DispatchQueue.main)
            .sink {  _ in } receiveValue: {  _ in }
            .store(in: &cancellables)
    }
}
