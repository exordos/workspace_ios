//
//  ChooseServerViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class ChooseServerViewModel: ObservableObject {

    @Published var model: ChooseServer
    private let apiClient: APIClient
    let userProfile: UserProfile
    private var cancellables: Set<AnyCancellable> = []
    @Published var actionErrorResult: LocalizedStringKey?
    @Published var loadingState: LoadingState = .initialized

    let baseUrlFieldViewModel = CommonInputViewModel(with: "Адрес организации", isRequired: false, keyBoardType: .emailAddress, textContentType: .username)


    init(apiClient: APIClient, model: ChooseServer, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
    }


    func setDefaultServerUrl() {
        model.baseUrl = "https://workspace.exordos.com"
    }

    func checkServerSettings() {
        ensureHttpPrefix(in: &model.baseUrl)
        loadingState = .loading
        apiClient.createPublisher(for: ServerSettingsRequest(with: model.baseUrl))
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
                let newServerConfig = ServerConfig(uuid: UUID().uuidString.lowercased(), baseUrl: model.baseUrl, imageUrl: response.realmUrl, name: response.realmName, apnsKeyUuid: apnsKeyUuid)
                userProfile.addServerConfig(newServerConfig)
                userProfile.selectServer(with: newServerConfig.uuid)
                self.loadingState = .loaded
            }
            .store(in: &cancellables)
    }

    func ensureHttpPrefix(in url: inout String) {

    }
}
