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

    struct ReportedEntity {
        let entity: ReportRequest.Entity
        let uuid: String
    }

    @ObservedObject var viewModel: ChatChannelsViewModel

    @State var shouldShowAddUserScene = false

    @Query var streams: [StreamData]

    @Query var folders: [FolderData]

    @State var entityToReport: ReportedEntity?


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
                    let sortedFilteredStreams = MessengerRowOrder.sorted(
                        filteredStreams,
                        unreadFirst: viewModel.userProfile.streamOrdering == .unreadFirst,
                        unreadCount: \.unreadCount
                    ) { $0.lastMessage?.createdAt }
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(sortedFilteredStreams) { stream in
                                ChatHeaderView(stream: stream, viewModel: viewModel)
                                    .onTapGesture {
                                        withAnimation {
                                            viewModel.selectedStream = stream
                                        }
                                    }
                                    .contextMenu(
                                        ContextMenu {
                                            Button {

                                            } label: {
                                                Text("Добавить в папку")
                                            }
                                            Button("Пожаловаться", systemImage: "", role: .destructive) {
                                                entityToReport = .init(entity: .stream, uuid: stream.uuid)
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
                                let sortedTopics = MessengerRowOrder.sorted(
                                    selectedStream.topics,
                                    unreadFirst: viewModel.userProfile.streamOrdering == .unreadFirst,
                                    unreadCount: \.unreadCount
                                ) { $0.lastMessage?.createdAt }
                                ForEach(sortedTopics, id: \.uuid) { topic in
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
                                                Button("Пожаловаться", systemImage: "", role: .destructive) {
                                                    entityToReport = .init(entity: .topic, uuid: topic.uuid)
                                                }
                                            }
                                        )
                                }
                            }
                        }
                    }
                    .background(Color.surface)
                    .padding(.leading, 80.0)
                    .modifier(TopicPanelSwipe {
                        if viewModel.selectedStream?.uuid == selectedStream.uuid {
                            viewModel.selectedStream = nil
                        }
                    })
                    .id(selectedStream.uuid)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .identity))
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
        .confirmationDialog("Выберите причину", item: $entityToReport, actions: { entityToReport in
            Button(ReportRequest.Reason.spam.description) {
                viewModel.onReportTap(entityToReport.entity, entityUuid: entityToReport.uuid, reason: .spam)
            }
            Button(ReportRequest.Reason.fraud.description) {
                viewModel.onReportTap(entityToReport.entity, entityUuid: entityToReport.uuid, reason: .fraud)
            }
            Button(ReportRequest.Reason.harassment.description) {
                viewModel.onReportTap(entityToReport.entity, entityUuid: entityToReport.uuid, reason: .harassment)
            }
            Button(ReportRequest.Reason.inappropriateContent.description) {
                viewModel.onReportTap(entityToReport.entity, entityUuid: entityToReport.uuid, reason: .inappropriateContent)
            }
            Button(ReportRequest.Reason.other.description) {
                viewModel.onReportTap(entityToReport.entity, entityUuid: entityToReport.uuid, reason: .other)
            }
            Button("Отмена", role: .cancel) {}
        }, message: { _ in
            Text("Выберите причину")
        })
        .showLoader(viewModel.loadingState == .loading, isFull: streams.isEmpty)
        .screenError(errorViewModel: $viewModel.errorViewModel, isFull: streams.isEmpty)
        .alertError(errorText: $viewModel.reportActionResult)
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


private struct TopicPanelSwipe: ViewModifier {
    let dismiss: () -> Void
    @State private var offset: CGFloat = 0
    private let dismissThreshold: CGFloat = 120

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        offset = value.translation.width
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        guard abs(dx) > abs(dy), abs(dx) > dismissThreshold else {
                            withAnimation(.spring()) { offset = 0 }
                            return
                        }
                        let direction: CGFloat = dx > 0 ? 1 : -1
                        withAnimation(.easeOut(duration: 0.25)) {
                            offset = direction * UIScreen.main.bounds.width
                        } completion: {
                            dismiss()
                        }
                    }
            )
    }
}
