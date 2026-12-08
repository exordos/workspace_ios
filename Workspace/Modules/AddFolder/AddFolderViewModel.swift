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

    private var cancellables: Set<AnyCancellable> = []

    let folderNameFieldViewModel = CommonInputViewModel(with: "Название папки", isRequired: false, isPassword: false)

    init(apiClient: APIClient, model: AddFolder, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
    }

    func createButtonTapped() {
        apiClient.createPublisher(for: AddFolderRequest(title: model.folderName, streams: model.selectedStreams))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    // Error
                }
            } receiveValue: { [weak self] streamCreationResponse in
                guard let self else { return }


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
