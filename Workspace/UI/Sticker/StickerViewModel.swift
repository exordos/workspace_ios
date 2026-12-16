//
//  StickerViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class StickerViewModel: ObservableObject {

    @Published private(set) var model: Sticker
    private let apiClient: APIClient
    @Published private(set) var responseData: StickerResponseData?
    @Published var loadingState: LoadingState = .initialized

    private var cancellables: Set<AnyCancellable> = []

    func authorizationHeaders() -> [String: String]  {
        return apiClient.authorizationHeaders(for: nil)
    }
    
    init(apiClient: APIClient, model: Sticker, responseData: StickerResponseData?) {
        self.apiClient = apiClient
        self.model = model
        self.responseData = responseData

        if responseData == nil {
            loadResponseData()
        } else {
            loadingState = .loaded
        }
    }

    func addBaseUrl(to stickerUrl: String) -> String {
        return apiClient.addBaseUrl(to: stickerUrl)
    }

    func loadResponseData() {
        loadingState = .loading
        apiClient.createPublisher(for: StickersRequest(uuid: model.uuid))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case let .failure(error) = completion {
                    self?.loadingState = .error
                }
            } receiveValue: { [weak self] response in
                self?.responseData = response.first
                self?.loadingState = .loaded
            }
            .store(in: &cancellables)
    }
}
