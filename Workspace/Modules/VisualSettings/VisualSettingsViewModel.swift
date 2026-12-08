//
//  VisualSettingsViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine


@Observable
final class VisualSettingsViewModel {

    private(set) var model: VisualSettings
    private let apiClient: APIClient
    var userProfile: UserProfile

    init(apiClient: APIClient, model: VisualSettings, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.model = model
        self.userProfile = userProfile
    }
}
