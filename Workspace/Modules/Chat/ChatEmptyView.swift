//
//  ChatEmptyView.swift
//  Workspace
//
//

import SwiftUI

struct ChatEmptyView: View {
    var body: some View {
        VStack(alignment: .center) {
            Spacer()
            Text("No messages")
            Spacer()
        }
    }
}

#Preview {
    ChatEmptyView()
}
