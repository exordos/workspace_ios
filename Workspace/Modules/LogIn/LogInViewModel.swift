//
//  LogInViewModel.swift
//  Workspace
//
//

import SwiftUI
import Combine

protocol LogInViewModelProtocol {

}

class LogInViewModel: LogInViewModelProtocol, ObservableObject {

    private var apiClient: APIClient
    @Published var model: LogIn
    @Published var urlToShow: URL?
    @Published var forgotPassword = false
    @Published var needsOtp = false
    let userProfile: UserProfile
    private var forgottenEmailString: String?
    @Published var loadingState: LoadingState = .initialized
    @Published var actionErrorResult: LocalizedStringKey?

    @Published var path = NavigationPath()

    var emailTimeout: Date?
    var supportPhone: String?
    var supportEmails: [String]?

    let loginFieldViewModel = CommonInputViewModel(with: "Логин", isRequired: false, keyBoardType: .emailAddress, textContentType: .username)

    let passwordFieldViewModel = CommonInputViewModel(with: "Пароль", isRequired: false, isPassword: true, textContentType: .password)

    let otpFieldViewModel = CommonInputViewModel(with: "Otp", isRequired: false, keyBoardType: .numberPad, textContentType: .oneTimeCode)

    lazy var projectsViewModel:ProjectsViewModel = {
        let model = Projects()
        let viewModel = ProjectsViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: self.userProfile)
        return viewModel
    }()

    struct Constants {
        static let unauthorizedKey = "unauthorized"
    }

    private var cancellables: Set<AnyCancellable> = []


    init(apiClient: APIClient, model: LogIn, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
    }

    func onAppear() {
    }

    func onError() {
        clearData()
    }

    func clearData() {
        model.login = ""
        model.password = ""
    }

    func exitTapped() {
        userProfile.removeCurrentTokenPair()
        userProfile.removeCurrentConfig()
    }

    func signIn() {
        loadingState = .loading
        model.login = model.login.trimmingCharacters(in: .whitespacesAndNewlines)
        apiClient.createPublisher(for: UserLogInRequest(with: model.login, password: model.password, otp: model.otp))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard let self else { return }
                if case let .failure(error) = completion {
                    if (error as? HTTPError) == .sessionExpired {
                        path.append(LoginRoute.otp(login: model.login, password: model.password))
                    } else {
                        self.actionErrorResult = "Неправильный логин или пароль"
                    }
                    self.loadingState = .loaded
                }
            } receiveValue: { [weak self] response in
                self?.userProfile.refreshToken = response.refreshToken
                self?.userProfile.accessToken = response.accessToken
                self?.userProfile.selectedServer?.userUuid = self?.getUserId(from: response.idToken)
                self?.loadingState = .loaded
                self?.path.append(LoginRoute.projects)
            }
            .store(in: &cancellables)
    }

    private func getUserId(from idToken: String) -> String? {
        let idTokenParts = idToken.split(separator: ".", omittingEmptySubsequences: true)

        guard idTokenParts.count > 1 else { return nil }

        var mainPart = String(idTokenParts[1])
        if mainPart.count % 4 == 3 {
            mainPart = mainPart + "="
        }
        let mainPartData = Data(base64Encoded: mainPart)
        let idTokenPayload = try? JSONDecoder().decode(IdTokenPayload.self, from: mainPartData ?? Data())

        return idTokenPayload?.sub
    }
}

struct IdTokenPayload: Decodable {
    let sub: String
}
