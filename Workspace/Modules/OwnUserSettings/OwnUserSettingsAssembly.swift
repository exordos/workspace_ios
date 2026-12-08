//
//  OwnUserSettingsAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct OwnUserSettingsAssembly {

    func assemble(with user: UserResponseData, and userProfile: UserProfile) -> some View {
        let model = OwnUserSettings(user: user)
        let viewModel = OwnUserSettingsViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: userProfile)
        let view = OwnUserSettingsView(viewModel: viewModel)
        return view
    }
}
