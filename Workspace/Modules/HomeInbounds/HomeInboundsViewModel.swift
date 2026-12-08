//
//  HomeInboundsViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import SwiftData
import Combine

final class HomeInboundsViewModel: ObservableObject {

    @Published private(set) var model: HomeInbounds
    private(set) var apiClient: APIClient
    let userProfile: UserProfile
    private(set) var eventHandler: EventHandler

    private var cancellables: Set<AnyCancellable> = []

    @Published var poolMessages: [MessageResponseData] = []

    init(apiClient: APIClient, model: HomeInbounds, userProfile: UserProfile, eventHandler: EventHandler) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
        self.eventHandler = eventHandler
    }
}
