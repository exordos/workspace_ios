//
//  ChatChannelsView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import SwiftData

enum ChatNavigationDestination: Hashable {
    case messages(String, String, Bool)
    case streamInfo(String, String)
    case streamSettings(String, String)
    case streamKeySettings(String, String)
    case userProfile(UserResponseData)
    case creationBase
    case createStream
    case createDirectStream
}

struct ChatChannelsView: View {

    @ObservedObject var viewModel: ChatChannelsViewModel

    @State var shouldShowAddUserScene = false

    @State private var offsetX: CGFloat = 0
    @GestureState private var dragX: CGFloat = 0
    private let dismissThreshold: CGFloat = 120

    @Query var streams: [StreamData]

    @Query var folders: [FolderData]

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            ZStack {
                VStack {
                    if !folders.isEmpty {
                        let sortedFolders = folders.sorted {
                            $0.createdAt < $1.createdAt
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12.0) {
                                ForEach(sortedFolders, id: \.self) { folder in
                                    FolderView(folder: folder, viewModel: viewModel)
                                }
                            }
                        }
                        .padding(.horizontal, 16.0)
                    }
                    let notArchivedStreams = streams.filter { $0.isArchived == false }
                    let filteredStreams = if let currentlySelectedFolder = viewModel.currentlySelectedFolder {
                        notArchivedStreams.filter { stream in
                            let folderItemIds = currentlySelectedFolder.folderItems.map { folderItem in folderItem.stream?.uuid }
                            return folderItemIds.contains(stream.uuid)
                        }
                    } else {
                        notArchivedStreams
                    }
                    let sortedFilteredStreams = filteredStreams.sorted {
                        if viewModel.userProfile.streamOrdering == .unreadFirst {
                            let firstHasUnread = $0.unreadCount > 0
                            let secondHasUnread = $1.unreadCount > 0

                            if firstHasUnread != secondHasUnread {
                                return firstHasUnread
                            }
                        }
                        guard let firstMessage = $0.lastMessage else {
                            return false
                        }

                        guard let secondMessage = $1.lastMessage else {
                            return true
                        }

                        return firstMessage.createdAt > secondMessage.createdAt
                    }
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(sortedFilteredStreams) { stream in
                                ChatHeaderView(stream: stream, viewModel: viewModel)
                                    .onTapGesture {
                                        withAnimation {
                                            viewModel.selectedStream = stream
                                        }
                                        viewModel.onTap(on: stream)
                                    }
                                    .contextMenu(
                                        ContextMenu {
                                            Button {

                                            } label: {
                                                Text("Добавить в папку")
                                            }

                                        }
                                    )
                            }
                        }
                    }
                }
                if let selectedStream = viewModel.selectedStream {
                    HStack {
                        Divider()
                            .background(Color.line10)
                        ScrollView {
                            LazyVStack(alignment: .leading) {
                                let topics = viewModel.loadedTopics
                                let sortedTopics = topics.sorted {
                                    if viewModel.userProfile.streamOrdering == .unreadFirst {
                                        let firstHasUnread = $0.unreadCount > 0
                                        let secondHasUnread = $1.unreadCount > 0

                                        if firstHasUnread != secondHasUnread {
                                            return firstHasUnread
                                        }
                                    }
                                    guard let firstMessage = $0.lastMessage else {
                                        return false
                                    }

                                    guard let secondMessage = $1.lastMessage else {
                                        return true
                                    }

                                    return firstMessage.createdAt > secondMessage.createdAt
                                }
                                ForEach(sortedTopics, id: \.self) { topic in
                                    TopicHeaderView(topic: topic, viewModel: viewModel)
                                        .onTapGesture {
                                            viewModel.saveChatViewModel(streamUuid: selectedStream.uuid, topicUuid: topic.uuid, isDirectMessages: selectedStream.isPrivate)
                                            viewModel.path.append(ChatNavigationDestination.messages(selectedStream.uuid, topic.uuid, selectedStream.isPrivate))
                                        }
                                        .contextMenu(
                                            ContextMenu {
                                                Button {

                                                } label: {
                                                    Text("Пометить прочитанным")
                                                }

                                            }
                                        )
                                }
                            }
                        }
                    }
                    .background(Color.surface)
                    .padding(.leading, 80.0)
                    .offset(x: offsetX + dragX)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing),
                        removal: .identity
                    ))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 20)
                            .onChanged { value in
                                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                                offsetX = value.translation.width
                            }
                            .onEnded { value in
                                let dx = value.translation.width
                                let dy = value.translation.height
                                guard abs(dx) > abs(dy), abs(dx) > dismissThreshold else {
                                    withAnimation(.spring()) { offsetX = 0 }
                                    return
                                }
                                let direction: CGFloat = dx > 0 ? 1 : -1
                                withAnimation(.easeOut(duration: 0.25)) {
                                    offsetX = direction * UIScreen.main.bounds.width
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    viewModel.selectedStream = nil
                                    offsetX = 0
                                }
                            }
                    )
                }
            }
            .navigationDestination(for: ChatNavigationDestination.self) { value in
                switch value {
                case let .messages(streamUuid, topicUuid, isDirectMessages):
                    if let selectedChatViewModel = viewModel.selectedChatViewModel {
                        ChatAssembly().view(from: selectedChatViewModel)
                    } else {
                        ChatAssembly().assemble(streamUuid: streamUuid, topicUuid: topicUuid, isDirectMessages: isDirectMessages, eventHandler: viewModel.eventHandler) {
                            viewModel.path.append(ChatNavigationDestination.streamInfo(streamUuid, topicUuid))
                        } onUserTap: { _ in

                        }
                    }
                case .creationBase:
                    CreationBaseAssembly().assemble {
                        viewModel.path.append(ChatNavigationDestination.createDirectStream)
                    } onStreamTap: {
                        viewModel.path.append(ChatNavigationDestination.createStream)
                    }
                case .createDirectStream:
                    CreateDirectStreamAssembly().assemble(with: viewModel.userProfile, eventHandler: viewModel.eventHandler) { streamUuid, topicUuid in
                        viewModel.saveChatViewModel(streamUuid: streamUuid, topicUuid: topicUuid, isDirectMessages: true)
                        viewModel.path.removeLast(viewModel.path.count)
                        viewModel.path.append(ChatNavigationDestination.messages(streamUuid, topicUuid, true))
                    }
                case .createStream:
                    CreateStreamAssembly().assemble(with: viewModel.userProfile, eventHandler: viewModel.eventHandler) { streamUuid, topicUuid in
                        viewModel.saveChatViewModel(streamUuid: streamUuid, topicUuid: topicUuid, isDirectMessages: false)
                        viewModel.path.removeLast(viewModel.path.count)
                        viewModel.path.append(ChatNavigationDestination.messages(streamUuid, topicUuid, false))
                    }
                case let .streamInfo(streamUuid, topicUuid):
                    StreamInfoAssembly().assemble(streamUuid: streamUuid, topicUuid: topicUuid, eventHandler: viewModel.eventHandler) {
                        viewModel.path.append(ChatNavigationDestination.streamSettings(streamUuid, topicUuid))
                    }
                case let .streamSettings(streamUuid, topicUuid):
                    StreamSettingsAssembly().assemble(streamUuid: streamUuid, topicUuid: topicUuid, eventHandler: viewModel.eventHandler) {
                        viewModel.path.append(ChatNavigationDestination.streamKeySettings(streamUuid, topicUuid))
                    }
                case let .streamKeySettings(streamUuid, topicUuid):
                    StreamKeySettingsAssembly().assemble(streamUuid: streamUuid, topicUuid: topicUuid, eventHandler: viewModel.eventHandler)
                case let .userProfile(userData):
                    ChatUserInfoAssembly().assemble()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("Мессенджер")
            .navigationBarItems(
                trailing: Button(action: {
                    viewModel.path.append(ChatNavigationDestination.creationBase)
                }) {
                    Image("addChat")
                }
            )

        }
        .onAppear {
            viewModel.onAppear()
        }
        .showLoader(viewModel.loadingState == .loading, isFull: streams.isEmpty)
        .screenError(errorViewModel: $viewModel.errorViewModel, isFull: streams.isEmpty)
    }
}

extension View {
    func animatedDrag() -> some View {
        modifier(DraggableModifier())
    }
}

struct DraggableModifier : ViewModifier {

    @State private var draggedOffset: CGSize = .zero

    func body(content: Content) -> some View {
        content
        .offset(
            CGSize(width: draggedOffset.width,
                   height:  0)
        )
        .gesture(
            DragGesture()
            .onChanged { value in
                self.draggedOffset = value.translation
            }
            .onEnded { value in
                self.draggedOffset = .zero
            }
        )
    }
}
