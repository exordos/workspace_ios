//
//  OwnUserSettingsView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

struct OwnUserSettingsView: View {

    @ObservedObject var viewModel: OwnUserSettingsViewModel

    var body: some View {
        VStack(alignment: .leading) {
            statusView
            PersonalInformationItemView(imageName: "userId", title: "User ID", value: viewModel.model.user.uuid)
            PersonalInformationItemView(imageName: "email", title: "Email", value: viewModel.model.user.email ?? "-")
            Spacer()
        }
        .navigationTitle("Personal Information")
        .navigationBarTitleDisplayMode(.inline)
    }

    var statusView: some View {
        HStack {
            AvatarView(avatarUrn: viewModel.model.user.avatar, baseUrl: viewModel.userProfile.selectedServer?.baseUrl ?? "", color: nil, name: viewModel.model.user.displayableName, enhanceImageRequest: viewModel.apiClient.addHeaders)
                .frame(width: 64.0, height: 64.0)
                .clipShape(Circle())
                .padding(EdgeInsets(top: 12.0, leading: 8.0, bottom: 12.0, trailing: 12.0))
            VStack(alignment: .leading, spacing: 8.0) {
                Text(viewModel.model.user.displayableName)
                    .foregroundStyle(Color.textHeaders)
                    .font(.system(size: 20, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("Online")
                    .foregroundStyle(Color.indicatorGreen)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer()
        }
    }
}

struct PersonalInformationItemView: View {
    let imageName: String
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        HStack(spacing: 12.0) {
            Image(imageName)
            VStack(alignment: .leading, spacing: 4.0) {
                Text(title)
                    .font(.system(size: 12.0))
                    .foregroundStyle(Color.textAdditional30)
                Text(value)
                    .font(.system(size: 14.0))
                    .foregroundStyle(Color.textHeaders)
            }
        }
        .padding(.horizontal, 12.0)
    }
}
