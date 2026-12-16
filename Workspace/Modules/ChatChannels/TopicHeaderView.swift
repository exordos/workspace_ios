//
//  TopicHeaderView.swift
//  Workspace
//
//

import SwiftUI

struct TopicHeaderView: View {

    let topic: TopicData
    let viewModel: ChatChannelsViewModel

    var body: some View {
        ZStack {
            HStack {
                Color(hex: topic.color)
                    .frame(width: 3.0, height: 47.0)
                    .padding(.horizontal, 12.0)
                VStack(alignment: .leading, spacing: 8.0) {
                    Text(topic.name)
                        .foregroundStyle(Color.textHeaders)
                        .font(.system(size: 14, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let lastMessage = topic.lastMessage {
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
                    if topic.unreadCount > 0 {
                        let badgeColor = topic.notificationMode == .mute ? Color.noticeDisable : Color.noticeBase
                        BadgeView(item: "\(topic.unreadCount)", color: badgeColor)
                    }
                    Spacer()
                    Button {
                        viewModel.setNextNotificationMode(for: topic)
                    } label: {
                        let imageName = switch (topic.notificationMode) {
                        case .default: "notificationsSmall"
                        case .follow, .unmute: "volumeSmall"
                        case .mute: "notificationsOffSmall"
                        }
                        Image(imageName)
                    }
                    .accentColor(Color.textAdditional30)

                }
                .padding(8.0)
            }
            VStack {
                Spacer()
                Divider()
                    .background(Color.line10)
            }
        }
        .frame(height: 64.0)
    }
}
