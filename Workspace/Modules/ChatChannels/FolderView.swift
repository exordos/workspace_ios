//
//  FolderView.swift
//  Workspace
//
//

import SwiftUI

struct FolderView: View {

    let folder: FolderData
    @ObservedObject var viewModel: ChatChannelsViewModel

    var body: some View {
        HStack(spacing: 2.0) {
            Text(folder.title)
                .foregroundStyle(folder.uuid == viewModel.currentlySelectedFolder?.uuid ?  Color.textHeaders : Color.textAdditional30)
                .font(.system(size: 14, weight: .medium))
                .onTapGesture {
                    viewModel.currentlySelectedFolder = folder
                }
            if folder.unreadCount > 0 {
                BadgeView(item: "\(folder.unreadCount)", color: Color.noticeBase)
            }
        }
        .padding(.vertical, 4.0)
    }
}
