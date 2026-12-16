//
//  KeyRequestMessageView.swift
//  Workspace
//
//

import SwiftUI
import SwiftData

struct KeyRequestMessageView: View {

    let viewModel: ChatViewModel
    let payload: MessagePayload.KeyRequest
    let author: UserData
    let messageUuid: String
    @Query var currentStreamArray: [StreamData]

    init(viewModel: ChatViewModel, payload: MessagePayload.KeyRequest, author: UserData, messageUuid: String, streamUuid: String) {
        self.viewModel = viewModel
        self.payload = payload
        self.author = author
        self.messageUuid = messageUuid

        let streamPredicate = #Predicate<StreamData> { stream in
            stream.uuid == streamUuid
        }
        _currentStreamArray = Query(filter: streamPredicate)
    }

    var body: some View {
        Text(attributedText)
            .multilineTextAlignment(.center)
            .environment(\.openURL, OpenURLAction { url in
                switch url.host {
                case "grant":
                    viewModel.sendGrant(for: payload, requestMessageUuid: messageUuid, currentStream: currentStreamArray.first)
                    return .handled
                case "reject":
                    viewModel.sendReject(for: payload, requestMessageUuid: messageUuid)
                    return .handled
                default:
                    return .discarded
                }
            })
    }

    private var attributedText: AttributedString {
        var text = AttributedString(viewModel.keyRequestMessage(for: payload, author: author))
        if let currentStream = currentStreamArray.first, currentStream.role == "owner", !viewModel.wasRequestFulfilled(payload: payload, messageUuid: messageUuid, streamUuid: viewModel.model.streamUuid, topicUuid: viewModel.model.topicUuid) {
            var grant = AttributedString(localized: "Grant")
            grant.underlineStyle = .single
            grant.link = URL(string: "action://grant")

            let space = AttributedString(" ")

            var reject = AttributedString(localized: "Reject")
            reject.underlineStyle = .single
            reject.link = URL(string: "action://reject")

            text.append(space)
            text.append(grant)
            text.append(space)
            text.append(reject)
        }
        return text
    }
}
