//
//  KeyGrantMessageView.swift
//  Workspace
//
//

import SwiftUI

struct KeyGrantMessageView: View {

    let viewModel: ChatViewModel
    let request: MessageData
    let grant: MessageData
    let requestPayload: MessagePayload.KeyRequest

    var body: some View {
        Text(viewModel.keyGrantMessage(for: grant, request: request, requestPayload: requestPayload))
            .font(.system(size: 14.0))
            .foregroundColor(Color.textAdditional30)
    }
}
