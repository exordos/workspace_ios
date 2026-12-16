//
//  ProfileAssembly.swift
//  Workspace
//
//  
//

import SwiftUI

struct ProfileAssembly {

    func assemble(with userProfile: UserProfile, eventHandler: EventHandler, onServerSwitch: @escaping (ServerConfig) -> Void) -> some View {
        let model = Profile()
        let viewModel = ProfileViewModel(apiClient: WorkspaceAPIClient.current, model: model, userProfile: userProfile, eventHandler: eventHandler, onServerSwitch: onServerSwitch)
        let view = ProfileView(viewModel: viewModel)
        return view
    }

    func view(from viewModel: ProfileViewModel) -> some View {
        let view = ProfileView(viewModel: viewModel)
        return view
    }
}
