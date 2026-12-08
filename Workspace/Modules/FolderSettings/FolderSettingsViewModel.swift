//
//  FolderSettingsViewModel.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

final class FolderSettingsViewModel: ObservableObject {

    @Published private(set) var model: FolderSettings
    private let apiClient: APIClient
    var onCreateFolderTap: () -> Void

    init(apiClient: APIClient, model: FolderSettings, onCreateFolderTap: @escaping () -> Void) {
        self.apiClient = apiClient
        self.model = model
        self.onCreateFolderTap = onCreateFolderTap
    }
}
