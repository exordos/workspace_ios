//
//  ProfileViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class ProfileViewModel: ObservableObject {

    @Published var model: Profile
    private(set) var apiClient: APIClient
    @Published var userProfile: UserProfile
    var eventHandler: EventHandler
    @Published var loadingState: LoadingState = .initialized
    @Published var actionErrorResult: LocalizedStringKey?
    private var cancellables: Set<AnyCancellable> = []
    let onServerSwitch: (ServerConfig) -> Void

    @Published var path = NavigationPath()

    let baseUrlFieldViewModel = CommonInputViewModel(with: "Адрес организации", isRequired: false, keyBoardType: .emailAddress, textContentType: .username)

    init(apiClient: APIClient, model: Profile, userProfile: UserProfile, eventHandler: EventHandler, onServerSwitch: @escaping (ServerConfig) -> Void) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
        self.eventHandler = eventHandler
        self.onServerSwitch = onServerSwitch
    }

    func logout() {
        userProfile.selectedServer?.projectUuid = nil
    }

    func setDefaultServerUrl() {
        model.newServerBaseUrl = "https://workspace.exordos.com"
    }

    func checkServerSettings() {
        loadingState = .loading
        apiClient.createPublisher(for: ServerSettingsRequest(with: model.newServerBaseUrl))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure = completion {
                    self?.actionErrorResult = "Данный сервер не настроен для работы с Workspace. Обратитесь к администратору"
                }
                self?.loadingState = .loaded
            } receiveValue: { [weak self] response in
                guard let self else { return }
                let apnsKeyUuid = UUID().uuidString.lowercased()
                self.userProfile.createApnsKey(with: apnsKeyUuid)
                let newServerConfig = ServerConfig(uuid: UUID().uuidString.lowercased(), baseUrl: model.newServerBaseUrl, imageUrl: response.realmUrl, name: response.realmName, apnsKeyUuid: apnsKeyUuid)
                userProfile.addServerConfig(newServerConfig)
                onServerSwitch(newServerConfig)
                self.loadingState = .loaded
            }
            .store(in: &cancellables)
    }
}
