//
//  MainTabBarView.swift
//  Workspace
//
//

import SwiftUI
import Combine
import SwiftData

struct MainTabBarView: View {

    @ObservedObject var viewModel: MainTabBarViewModel
    var userProfile: UserProfile

    @State var selectedTabIndex: Int = 0

    var body: some View {
        contentView
    }

    private var contentView: some View {
        TabView(selection: $selectedTabIndex) {
            HomeAssembly().view(from: viewModel.homeViewModel)
                .tabItem {
                    MainTabBar.Tab.home.image
                }
                .tag(1)
            ChatChannelsAssembly().view(from: viewModel.chatChannelsViewModel)
                .tabItem {
                    MainTabBar.Tab.chat.image
                }
                .tag(2)
            ProfileAssembly().view(from: viewModel.profileViewModel)
                .tabItem {
                    MainTabBar.Tab.profile.image
                }
                .tag(3)
        }
        .onAppear {
            viewModel.onAppear()
        }
        .modelContainer(viewModel.eventHandlerStorage.currentEventHandler.modelContainer)
    }
}
