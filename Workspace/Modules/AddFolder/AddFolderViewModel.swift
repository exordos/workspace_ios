//
//  AddFolderViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class AddFolderViewModel: ObservableObject {

    @Published var model: AddFolder
    private(set) var apiClient: APIClient
    let userProfile: UserProfile
    @Published var loadingState: LoadingState = .initialized
    @Published var actionErrorResult: LocalizedStringKey?
    let onSuccess: () -> Void

    private var cancellables: Set<AnyCancellable> = []

    let folderNameFieldViewModel = CommonInputViewModel(with: "Folder name", isRequired: false, isPassword: false)

    init(apiClient: APIClient, model: AddFolder, userProfile: UserProfile, onSuccess: @escaping () -> Void) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
        self.onSuccess = onSuccess
    }

    func createButtonTapped() {
        loadingState = .loading
        apiClient.createPublisher(for: AddFolderRequest(title: model.folderName, streams: model.selectedStreams))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.actionErrorResult = "Something went wrong. Please try again later."
                    self?.loadingState = .error
                }
            } receiveValue: { [weak self] streamCreationResponse in
                guard let self else { return }
                self.onSuccess()
                self.loadingState = .loaded

            }
            .store(in: &cancellables)
    }

    func userCheckboxCheck(stream: StreamData) {
        if let index = model.selectedStreams.firstIndex(of: stream) {
            model.selectedStreams.remove(at: index)
        } else {
            model.selectedStreams.append(stream)
        }
    }
}
