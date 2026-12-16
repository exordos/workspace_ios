//
//  ChatView.swift
//  Workspace
//
//  
//

import SwiftUI
import SwiftData
import Combine
import JitsiMeetSDK
import GiphyUISDK

struct ChatView: View {

    @ObservedObject var viewModel: ChatViewModel
    @State var shouldPresentCallScene = false

    @Query var messages: [MessageData]
    @Query var currentStreamArray: [StreamData]

    @State var messageToReport: MessageData?

    init(viewModel: ChatViewModel, streamUuid: String, topicUuid: String) {
        self.viewModel = viewModel

        let messagesPredicate = #Predicate<MessageData> { message in
            message.stream?.uuid == streamUuid && message.topic?.uuid == topicUuid
        }
        _messages = Query(filter: messagesPredicate, sort: \MessageData.createdAt)

        let streamPredicate = #Predicate<StreamData> { stream in
            stream.uuid == streamUuid
        }
        _currentStreamArray = Query(filter: streamPredicate)
    }

    var body: some View {
        VStack {
            if messages.isEmpty {
                ChatEmptyView()
            } else {
                ScrollView {
                    ScrollViewReader { value in
                        LazyVStack(spacing: 8.0) {
                            ForEach(Array(messages.enumerated()), id: \.element.uuid) { index, message in
                                ChatMessageView(viewModel: viewModel,
                                                message: message,
                                                previousMessage: index > 0 ? messages[index - 1] : nil,
                                                nextMessage: index + 1 < messages.count ? messages[index + 1] : nil,
                                                referenceMessage: nil,
                                                currentStream: currentStreamArray.first,
                                                isCurrentUser: message.isOwn,
                                                currentJitsiBaseUrl: viewModel.eventHandler.meetUrl,
                                                enhanceImageUrl: viewModel.apiClient.addBaseUrl,
                                                enhanceImageRequest: viewModel.apiClient.addHeaders,
                                                onTapOnCallView: viewModel.didTapOnCallMessage)
                                    .id(message.uuid)
                                    .contextMenu(
                                        ContextMenu {
                                            ControlGroup {
                                                AddReactionButton(emoji: "👍", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                AddReactionButton(emoji: "😀", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                AddReactionButton(emoji: "❤️", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                            }
                                            Menu("Добавить реакцию") {
                                                ControlGroup {
                                                    AddReactionButton(emoji: "✍️", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                    AddReactionButton(emoji: "🫡", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                    AddReactionButton(emoji: "😬", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                }
                                                ControlGroup {
                                                    AddReactionButton(emoji: "🙏", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                    AddReactionButton(emoji: "✋", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                    AddReactionButton(emoji: "😅", messageUuid: message.uuid, onTap: viewModel.didTapAddReaction)
                                                }
                                            }
                                            Button {
                                                viewModel.onInitialQuoteMessageTapped(message)
                                            } label: {
                                                Text("Ответить")
                                            }
                                            if message.isOwn {
                                                Button {
                                                    viewModel.onEditMessageTapped(message)
                                                } label: {
                                                    Text("Редактировать")
                                                }
                                            }
                                            Button("Пожаловаться", systemImage: "", role: .destructive) {
                                                messageToReport = message
                                            }
                                        }
                                    )
                            }
                        }
                        .onAppear { 
                            value.scrollTo(messages.last?.uuid, anchor: .bottom)
                        }
                        .onChange(of: messages.count) { _, _ in
                            value.scrollTo(messages.last?.uuid, anchor: .bottom)
                        }
                        .padding(12.0)
                    }
                }
                .background(Color.background)
            }
            if viewModel.shouldRequestEncryptionKey(for: currentStreamArray.first) {
                PrimaryButton(title: "Запросить ключ") {
                    viewModel.sendEncryptedKeyRequest(with: currentStreamArray.first)
                }
                .padding(12.0)
            } else {
                ChatInputView(viewModel: viewModel, typedMessage: $viewModel.inputText, image: $viewModel.image, onSend: {
                    Task {
                        await viewModel.onSendButtonTapped(with: currentStreamArray.first)
                    }
                })
                .padding(12.0)
            }
        }
        .alertError(errorText: $viewModel.reportActionResult)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(currentStreamArray.first?.name ?? "Диалог")
        .toolbar {
            if let currentStream = currentStreamArray.first, !currentStream.hasEncryption {
                Button {
                    viewModel.didTapOnCallButton()
                } label: {
                    Image(systemName: "phone.fill")
                }
            }
            Button {
                viewModel.onInfoButtonTap()
            } label: {
                Image("streamInfo")
            }
        }
        .confirmationDialog("Выберите причину", item: $messageToReport, actions: { messageToReport in
            Button(ReportRequest.Reason.spam.description) {
                viewModel.onReportTap(messageUuid: messageToReport.uuid, reason: .spam)
            }
            Button(ReportRequest.Reason.fraud.description) {
                viewModel.onReportTap(messageUuid: messageToReport.uuid, reason: .fraud)
            }
            Button(ReportRequest.Reason.harassment.description) {
                viewModel.onReportTap(messageUuid: messageToReport.uuid, reason: .harassment)
            }
            Button(ReportRequest.Reason.inappropriateContent.description) {
                viewModel.onReportTap(messageUuid: messageToReport.uuid, reason: .inappropriateContent)
            }
            Button(ReportRequest.Reason.other.description) {
                viewModel.onReportTap(messageUuid: messageToReport.uuid, reason: .other)
            }
            Button("Отмена", role: .cancel) {}
        }, message: { _ in
            Text("Выберите причину")
        })
        .fullScreenCover(item: $viewModel.jitsiNameItem) { item in
            JitsiMeetViewWrapper(room: item.jitsiName) {

            }
        }
        .onAppear {
            viewModel.onAppear(shouldLoadMessages: true)
        }
    }
}

struct AddReactionButton: View {
    let emoji: String
    let messageUuid: String
    let onTap: (String, String) -> Void

    var body: some View {
        Button {
            onTap(emoji, messageUuid)
        } label: {
            Text(emoji)
        }
    }
}
