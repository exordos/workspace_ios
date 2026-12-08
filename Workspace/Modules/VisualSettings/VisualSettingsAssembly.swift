//
//  VisualSettingsAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct VisualSettingsAssembly {

    func assemble(with userProfile: UserProfile) -> some View {
        let model = VisualSettings()
        let viewModel = VisualSettingsViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: userProfile)
        let view = VisualSettingsView(viewModel: viewModel)
        return view
    }
}
