//
//  AddFolderView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import SwiftData

struct AddFolderView: View {

    @ObservedObject var viewModel: AddFolderViewModel
    @Query var streams: [StreamData]

    var body: some View {

        VStack(spacing: 12.0) {
            CommonInputView(viewModel: viewModel.folderNameFieldViewModel, text: $viewModel.model.folderName)
            ScrollView {
                LazyVStack(alignment: .leading) {
                    ForEach(streams) { stream in
                        FolderStreamView(stream: stream, viewModel: viewModel)
                    }
                }
            }
            PrimaryButton(title: "Create", action: viewModel.createButtonTapped)
        }
        .padding(.horizontal, 12.0)
        .showLoader(viewModel.loadingState == .loading)
        .alertError(errorText: $viewModel.actionErrorResult)
    }
}

struct FolderStreamView: View {

    let stream: StreamData
    @ObservedObject var viewModel: AddFolderViewModel

    var body: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .center) {
                Button {
                    viewModel.userCheckboxCheck(stream: stream)
                } label: {
                    ZStack {
                        Image(viewModel.model.selectedStreams.contains(stream) ? "checkboxOn" : "checkboxOff")
                            .accentColor(Color.primary)
                        if viewModel.model.selectedStreams.contains(stream) {
                            Image("checkboxTick")
                        }
                    }
                    .padding(.trailing, 8.0)
                }

                ZStack {
                    HStack {
                        AvatarView(avatarUrn: stream.avatarString, baseUrl: viewModel.userProfile.selectedServer?.baseUrl ?? "", color: stream.color, name: stream.name, enhanceImageRequest: viewModel.apiClient.addHeaders)
                            .frame(width: 40, height: 40.0)
                            .clipShape(Circle())
                            .padding(EdgeInsets(top: 12.0, leading: 8.0, bottom: 12.0, trailing: 12.0))
                        VStack(alignment: .leading, spacing: 8.0) {
                            Text(stream.name)
                                .foregroundStyle(Color.textHeaders)
                                .font(.system(size: 14, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            if let lastMessage = stream.lastMessage {
                                HStack {
                                    Text(lastMessage.author?.displayableName ?? String(localized: "User"))
                                        .foregroundStyle(Color.textHeaders)
                                        .font(.system(size: 14, weight: .medium))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Text(lastMessage.payload.thumbnail)
                                        .foregroundStyle(Color.textAdditional50)
                                        .font(.system(size: 12))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            let unreadCount = stream.activeUnreadCount > 0 ? stream.activeUnreadCount : stream.passiveUnreadCount
                            if unreadCount > 0 {
                                let badgeColor = stream.activeUnreadCount > 0 ? Color.noticeBase : Color.noticeDisable
                                BadgeView(item: "\(unreadCount)", color: badgeColor)
                            }
                            Spacer()
                            if let lastMessage = stream.lastMessage {
                                Text(DateFormatter.timeFormatter.string(from: lastMessage.createdAt))
                                    .foregroundStyle(Color.messageTimeColor)
                                    .font(.system(size: 12))
                            }
                        }
                        .padding(EdgeInsets(top: 4.0, leading: 8.0, bottom: 4.0, trailing: 0.0))
                    }
                }
                .frame(height: 64.0)
            }
            Divider()
                .background(Color.line10)
        }
    }
}
