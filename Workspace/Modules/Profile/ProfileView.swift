//
//  ProfileView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine

enum ProfileRoute: Hashable {
    case ownUserSettings(UserResponseData)
    case visualSettings
    case folderSettings
    case createFolder
    case login(isFirstOrganization: Bool)
    case otp(login: String, password: String)
    case projects
}

struct ProfileView: View {

    @ObservedObject var viewModel: ProfileViewModel

    @State var shouldShowAddOrganizationView = false

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            ZStack {
                VStack(alignment: .leading) {
                    personalInformationView
                    organizationsView
                    if viewModel.eventHandler.ownUser != nil {
                        descriptionView
                    }
                    settingsView
                    Button {
                        viewModel.logout()
                    } label: {
                        Text("Выйти")
                    }
                    .padding(.horizontal, 12.0)
                    .accentColor(Color.indicatorRed)
                    Spacer()
                }
                if shouldShowAddOrganizationView {
                    ZStack {
                        ChooseServerContentView(viewModel: viewModel.baseUrlFieldViewModel, text: $viewModel.model.newServerBaseUrl, onAddTap: viewModel.checkServerSettings, onSetDefaultTap: viewModel.setDefaultServerUrl)
                            .padding(12.0)
                    }
                }
            }
            .navigationTitle("Мой профиль")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case let .ownUserSettings(userData):
                    OwnUserSettingsAssembly().assemble(with: userData, and: viewModel.userProfile)
                case .folderSettings:
                    FolderSettingsAssembly().assemble() {
                        viewModel.path.append(ProfileRoute.createFolder)
                    }
                case .visualSettings:
                    VisualSettingsAssembly().assemble(with: viewModel.userProfile)
                case .login:
                    LogInAssembly().assemble(with: viewModel.userProfile)
                case let .otp(login, password):
                    OtpAssembly().assemble(login: login, password: password, userProfile: viewModel.userProfile) {
                        viewModel.path.append(ProfileRoute.projects)
                    }
                case .createFolder:
                    AddFolderAssembly().assemble(with: viewModel.userProfile) {
                        viewModel.path.removeLast()
                    }
                case .projects:
                    ProjectsAssembly().assemble(with: viewModel.userProfile)
                }
            }
        }
    }

    var personalInformationView: some View {
        HStack {
            AvatarView(avatarUrn: viewModel.eventHandler.ownUser?.avatar, baseUrl: viewModel.userProfile.selectedServer?.baseUrl ?? "", color: nil, name: viewModel.eventHandler.ownUser?.displayableName ?? "", enhanceImageRequest: viewModel.apiClient.addHeaders)
                .frame(width: 64.0, height: 64.0)
                .clipShape(Circle())
                .padding(EdgeInsets(top: 12.0, leading: 8.0, bottom: 12.0, trailing: 12.0))
            VStack(alignment: .leading, spacing: 8.0) {
                Text(viewModel.eventHandler.ownUser?.displayableName ?? "")
                    .foregroundStyle(Color.textHeaders)
                    .font(.system(size: 20, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("В сети")
                    .foregroundStyle(Color.indicatorGreen)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer()
        }
    }

    var descriptionView: some View {
        Group {
            Text("ОПИСАНИЕ")
                .foregroundStyle(Color.textAdditional30)
                .font(.system(size: 14))
            SettingsItem(imageName: "personalInfo", title: "Личная информация") {
                if let ownUser = viewModel.eventHandler.ownUser {
                    viewModel.path.append(ProfileRoute.ownUserSettings(ownUser))
                }
            }
        }
        .padding(.horizontal, 12.0)
    }

    var settingsView: some View {
        Group {
            Text("НАСТРОЙКИ")
                .foregroundStyle(Color.textAdditional30)
                .font(.system(size: 14))
            SettingsItem(imageName: "folderSettings", title: "Отображение папок") {
                viewModel.path.append(ProfileRoute.folderSettings)
            }
            SettingsItem(imageName: "appearance", title: "Внешний вид") {
                viewModel.path.append(ProfileRoute.visualSettings)
            }
        }
        .padding(.horizontal, 12.0)
    }

    var organizationsView: some View {
        VStack {
            ForEach(viewModel.userProfile.serverConfigs, id: \.self) { serverConfig in
                HStack {
                    AsyncImage(url: URL(string: serverConfig.imageUrl)) { image in
                        image
                            .resizable()
                            .frame(width: 30, height: 30)
                    } placeholder: {
                        Image("serverIcon")
                            .resizable()
                            .frame(width: 30, height: 30)
                    }
                    Text(serverConfig.name)
                        .foregroundStyle(Color.textHeaders)
                        .font(.system(size: 14.0))
                    Spacer()
                    if serverConfig.uuid == viewModel.userProfile.selectedServerUuid {
                        Image("check")
                            .foregroundStyle(Color.primary)
                    }
                }
                .onTapGesture {
                    viewModel.onServerSwitch(serverConfig)
                }
            }
            Button {
                shouldShowAddOrganizationView = true
            } label: {
                Text("+ Добавить организацию")
                    .font(.system(size: 14.0))
                    .accentColor(Color.primary)
            }
        }
        .padding(12.0)
    }
}
