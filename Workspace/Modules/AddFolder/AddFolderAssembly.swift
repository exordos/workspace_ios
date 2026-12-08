//
//  AddFolderAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct AddFolderAssembly {

    func assemble(with userProfile: UserProfile) -> some View {
        let model = AddFolder()
        let viewModel = AddFolderViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: userProfile)
        let view = AddFolderView(viewModel: viewModel)
        return view
    }
}
