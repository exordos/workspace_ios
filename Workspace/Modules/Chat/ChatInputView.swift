//
//  ChatInputView.swift
//  Workspace
//
//

import SwiftUI
import PhotosUI

struct ChatInputView: View {

    @ObservedObject var viewModel: ChatViewModel
    @Binding var typedMessage: String
    @State var selectedItem: PhotosPickerItem?
    @Binding var image: Image?
    @State var shouldPresentStickerSelection = false
    let onSend: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            if shouldPresentStickerSelection {

            } else if let editingMessage = viewModel.editingMessage {
                let messageUIO = MessageUIO(with: editingMessage)
                if let messageContent = viewModel.messageContent(from: messageUIO) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Редактируемое сообщение")
                                .foregroundStyle(Color.indicatorOrange)
                                .font(.system(size: 12.0))
                                .lineLimit(1)
                            TextMessageContent(viewModel: viewModel, content: messageContent, author: nil, isOwn: true, initialMessageCreatedAt: messageUIO.createdAt)
                        }
                        Spacer()
                        Button {
                            viewModel.clearEditingMessage()
                        } label: {
                            Image("cross")
                        }
                    }
                    .padding(8.0)
                    .background(Color.background)
                    .referenced()
                }
            } else if !viewModel.quotedMessages.isEmpty {
                if viewModel.quotedMessages.count == 1, let quotedMessage = viewModel.quotedMessages.first, let messageContent = viewModel.messageContent(from: quotedMessage.message) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Цитируемое сообщение")
                                .foregroundStyle(Color.indicatorOrange)
                                .font(.system(size: 12.0))
                                .lineLimit(1)
                            TextMessageContent(viewModel: viewModel, content: messageContent, author: nil, isOwn: true, initialMessageCreatedAt: quotedMessage.message.createdAt)
                        }
                        Spacer()
                        Button {
                            viewModel.clearQuotedMessage()
                        } label: {
                            Image("cross")
                        }
                    }
                    .padding(8.0)
                    .background(Color.background)
                    .referenced()
                }
            }
            if let image {
                image
                    .resizable()
                    .frame(width: 100.0, height: 100.0)
            }
            HStack {
                HStack {
                    PhotosPicker(selection: $selectedItem, matching: .images, preferredItemEncoding: .automatic) {
                        Image("attachFile")
                    }
                    ZStack(alignment: .trailing) {
                        TextField("", text: $typedMessage, axis: .vertical)
                            .lineLimit(4)
                        Button {
                        } label: {
                            Image("addSticker")
                        }
                    }
                }
                .padding(8.0)
                .background(Color.background)
                .clipShape(RoundedRectangle(cornerRadius: 12.0))
                Button {
                    onSend()
                } label: {
                    ZStack {
                        Color.primary
                        Image("send")
                            .foregroundStyle(Color.onPrimary)
                    }
                    .frame(width: 46.0, height: 46.0)
                    .clipShape(RoundedRectangle(cornerRadius: 12.0))
                }
            }
            .onChange(of: selectedItem) { _, newItem in
                Task {
                    if let newItem {
                        if let newImage = try? await newItem.loadTransferable(type: Image.self) {
                            image = newImage
                        }
                    }
                }
            }
        }
        .background(Color.surface)
    }
}
