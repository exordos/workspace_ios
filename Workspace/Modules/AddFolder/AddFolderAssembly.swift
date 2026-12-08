//
//  AddFolderAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct AddFolderAssembly {

    func assemble(with userProfile: UserProfile, onSuccess: @escaping () -> Void) -> some View {
        let model = AddFolder()
        let viewModel = AddFolderViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: userProfile, onSuccess: onSuccess)
        let view = AddFolderView(viewModel: viewModel)
        return view
    }
}
