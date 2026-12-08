//
//  OwnUserSettingsViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class OwnUserSettingsViewModel: ObservableObject {

    @Published private(set) var model: OwnUserSettings
    private(set) var apiClient: APIClient
    let userProfile: UserProfile

    init(apiClient: APIClient, model: OwnUserSettings, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
    }
}
