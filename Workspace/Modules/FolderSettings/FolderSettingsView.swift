//
//  FolderSettingsView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import SwiftData

struct FolderSettingsView: View {

    @ObservedObject var viewModel: FolderSettingsViewModel

    @Query var folders: [FolderData]

    var body: some View {
        ScrollView {
            VStack {
                ForEach(folders) { folder in
                    FolderListView(folder: folder, viewModel: viewModel)
                }
                Button {
                    viewModel.onCreateFolderTap()
                } label: {
                    Text("+ Создать папку")
                        .foregroundStyle(Color.primary)
                        .font(.system(size: 14.0))
                }

            }
            .padding(.horizontal, 12.0)
        }
        .navigationTitle("Отображение папок")
    }
}

struct FolderListView: View {

    let folder: FolderData
    @ObservedObject var viewModel: FolderSettingsViewModel

    var body: some View {
        VStack {
            HStack {
                Text("\(folder.title) (\(folder.folderItems.count))")
                    .foregroundStyle(Color.textHeaders)
                    .font(.system(size: 14))
                Spacer()
                Image("chevronRight")
            }
        }
        .padding(.vertical, 12.0)
    }
}
