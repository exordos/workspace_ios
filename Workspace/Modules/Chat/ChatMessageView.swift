//
//  ChatMessageView.swift
//  Workspace
//
//

import SwiftUI
import Kingfisher

enum MessagePart: Hashable {
    case image(fileName: String, urn: String)
    case sticker(fileName: String, urn: String)
    case file(fileName: String, uuid: String)
    case quote(displayName: String, uuid: String, text: String)
    case plainText(text: String)
}

struct ChatMessageView: View {
    let viewModel: ChatViewModel
    let message: MessageData
    let previousMessage: MessageData?
    let nextMessage: MessageData?
    let referenceMessage: MessageData?
    let currentStream: StreamData?
    let isCurrentUser: Bool
    let currentJitsiBaseUrl: String
    let enhanceImageUrl: (String) -> String
    let enhanceImageRequest: (URLRequest) -> URLRequest
    let onTapOnCallView: (String) -> Void

    var body: some View {
        switch message.payload {
        case let .markdown(markdownPayload):
            MarkdownMessageView(viewModel: viewModel,
                                content: markdownPayload.content,
                                author: message.author,
                                isOwn: message.isOwn,
                                isPrivate: currentStream?.isPrivate ?? false,
                                createdAt: message.createdAt,
                                reactions: message.reactions,
                                currentJitsiBaseUrl: currentJitsiBaseUrl,
                                nextMessage: nextMessage,
                                previousMessage: previousMessage,
                                enhanceImageUrl: enhanceImageUrl,
                                enhanceImageRequest: enhanceImageRequest,
                                onTapOnCallView: onTapOnCallView)
        case let .e2ee(e2eePayload):
            if let text = viewModel.decryptedMessage(from: e2eePayload, currentStreamUuid: viewModel.model.streamUuid) {
                MarkdownMessageView(viewModel: viewModel,
                                    content: text,
                                    author: message.author,
                                    isOwn: message.isOwn,
                                    isPrivate: currentStream?.isPrivate ?? false,
                                    createdAt: message.createdAt,
                                    reactions: message.reactions,
                                    currentJitsiBaseUrl: currentJitsiBaseUrl,
                                    nextMessage: nextMessage,
                                    previousMessage: previousMessage,
                                    enhanceImageUrl: enhanceImageUrl,
                                    enhanceImageRequest: enhanceImageRequest,
                                    onTapOnCallView: onTapOnCallView)
            } else {
                EncryptedMessageView(viewModel: viewModel,
                                     author: message.author,
                                     isOwn: message.isOwn,
                                     isPrivate: currentStream?.isPrivate ?? false,
                                     createdAt: message.createdAt,
                                     nextMessage: nextMessage,
                                     previousMessage: previousMessage)
            }
        case let .keyRequest(keyRequestPayload):
            if let author = message.author {
                KeyRequestMessageView(viewModel: viewModel, payload: keyRequestPayload, author: author, messageUuid: message.uuid, streamUuid: viewModel.model.streamUuid)
            } else {
                Text("Данное сообщение не поддерживается в Workspace")
            }
        case .keyGrant:
            if let referenceMessage, case let .keyRequest(payload) = referenceMessage.payload {
                KeyGrantMessageView(viewModel: viewModel, request: referenceMessage, grant: message, requestPayload: payload)
            } else {
                Text("Данное сообщение не поддерживается в Workspace")
            }
        case let .keyReject(keyRejectPayload):
            KeyRejectMessageView(viewModel: viewModel, payload: keyRejectPayload)
        case let .keyAnnounced(keyAnnouncedPayload):
            KeyAnnouncedMessageView(viewModel: viewModel, payload: keyAnnouncedPayload)
        case .undefined:
            Text("Данное сообщение не поддерживается в Workspace")
        }
    }
}

