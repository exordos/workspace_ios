//
//  MainTabBarViewModel.swift
//  Workspace
//
//

import SwiftUI
import Combine

protocol MainTabBarViewModelProtocol {}

final class MainTabBarViewModel: MainTabBarViewModelProtocol, ObservableObject {

    private let apiClient: APIClient
    @Published private(set) var model: MainTabBar
    let userProfile: UserProfile
    let eventHandlerStorage: EventHandlerStorage

    lazy var voiceCallViewModel: VoiceCallViewModel = {
        let model = VoiceCall()
        return VoiceCallViewModel(apiClient: apiClient, model: model)
    }()

    lazy var mailViewModel: MailViewModel = {
        let model = Mail()
        return MailViewModel(apiClient: apiClient, model: model)
    }()

    lazy var calendarViewModel: CalendarViewModel = {
        let model = Calendar()
        return CalendarViewModel(apiClient: apiClient, model: model)
    }()

    lazy var chatChannelsViewModel: ChatChannelsViewModel = {
        let model = ChatChannels()
        return ChatChannelsViewModel(apiClient: apiClient, model: model, userProfile: userProfile, eventHandler: eventHandlerStorage.currentEventHandler)
    }()

    lazy var profileViewModel: ProfileViewModel = {
        let model = Profile()
        return ProfileViewModel(apiClient: apiClient, model: model, userProfile: userProfile, eventHandler: eventHandlerStorage.currentEventHandler) { [weak self] serverConfig in
            guard let self else { return }
            self.eventHandlerStorage.selectServer(serverConfig)
            self.profileViewModel.eventHandler = self.eventHandlerStorage.currentEventHandler
            self.homeViewModel.eventHandler = self.eventHandlerStorage.currentEventHandler
            self.chatChannelsViewModel.eventHandler = self.eventHandlerStorage.currentEventHandler
        }
    }()

    lazy var homeViewModel: HomeViewModel = {
        let model = Home()
        return HomeViewModel(apiClient: apiClient, model: model, userProfile: userProfile, eventHandler: eventHandlerStorage.currentEventHandler)
    }()


    init(apiClient: APIClient, model: MainTabBar, userProfile: UserProfile, eventHandlerStorage: EventHandlerStorage) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
        self.eventHandlerStorage = eventHandlerStorage
    }

    func onAppear() {
        eventHandlerStorage.onAppear()
    }
}

extension MainTabBar.Tab {
    var image: Image {
        switch self {
        case .chat:
            return Image("chatTab", label: Text(rawValue))
        case .profile:
            return Image("profileTab", label: Text(rawValue))
        case .home:
            return Image("home", label: Text(rawValue))
        }
    }
}

