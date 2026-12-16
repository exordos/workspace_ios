//
//  ChatHeaderView.swift
//  Workspace
//
//

import SwiftUI

struct ChatHeaderView: View {

    let stream: StreamData
    @ObservedObject var viewModel: ChatChannelsViewModel

    var body: some View {
        let lastMessage = stream.lastMessage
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
                    if let lastMessage {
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
                    if let lastMessage {
                        Text(DateFormatter.timeFormatter.string(from: lastMessage.createdAt))
                            .foregroundStyle(Color.messageTimeColor)
                            .font(.system(size: 12))
                    }
                }
                .padding(EdgeInsets(top: 4.0, leading: 8.0, bottom: 4.0, trailing: 0.0))
            }
            if viewModel.selectedStream == nil {
                VStack {
                    Spacer()
                    Divider()
                        .background(Color.line10)
                }
            }
        }
        .frame(height: 64.0)
        .padding(.horizontal, 12.0)
    }
}
