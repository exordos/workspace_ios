//
//  KeyAnnouncedMessageView.swift
//  Workspace
//
//

import SwiftUI

struct KeyAnnouncedMessageView: View {

    let viewModel: ChatViewModel
    let payload: MessagePayload.KeyAnnounced

    var body: some View {
        Text("Encryption key updated")
            .font(.system(size: 14.0))
            .foregroundColor(Color.textAdditional30)
    }
}
