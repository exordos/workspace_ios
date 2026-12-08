//
//  FolderSettingsAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct FolderSettingsAssembly {

    func assemble(onCreateFolderTap: @escaping () -> Void) -> some View {
        let model = FolderSettings()
        let viewModel = FolderSettingsViewModel(apiClient: WorkspaceAPIClient.current, model: model, onCreateFolderTap: onCreateFolderTap)
        let view = FolderSettingsView(viewModel: viewModel)
        return view
    }
}
