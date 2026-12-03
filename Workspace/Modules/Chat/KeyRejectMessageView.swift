//
//  KeyRejectMessageView.swift
//  Workspace
//
//

import SwiftUI

struct KeyRejectMessageView: View {

    let viewModel: ChatViewModel
    let payload: MessagePayload.KeyReject

    var body: some View {
        Text("Запрос отклонён")
            .font(.system(size: 14.0))
            .foregroundColor(Color.textAdditional30)
    }
}
