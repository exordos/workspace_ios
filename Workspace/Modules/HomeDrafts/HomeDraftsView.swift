//
//  HomeDraftsView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import SwiftData

struct HomeDraftsView: View {

    @ObservedObject var viewModel: HomeDraftsViewModel

    @Query var drafts: [DraftData]

    var body: some View {
        mainView
            .navigationTitle("Drafts")
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    var mainView: some View {
        if drafts.isEmpty {
            VStack {
                Text("No drafts")
            }
        } else {
            ScrollView {
                VStack(alignment: .leading) {
                    ForEach(drafts, id: \.self) { draft in
                        VStack(alignment: .leading) {
                                HStack(spacing: 8.0) {
                                    Text("Channel")
                                        .font(.system(size: 14.0))
                                        .foregroundStyle(Color.textHeaders)
                                        .padding(.horizontal, 8.0)
                                        .padding(.vertical, 6.0)
                                        .background(Color.surface)
                                        .clipShape(RoundedRectangle(cornerRadius: 100.0))
                                    Text(draft.stream?.name ?? "")
                                        .lineLimit(1)
                                        .font(.system(size: 14.0))
                                        .foregroundStyle(Color.textHeaders)
                                    Text(draft.topic?.name ?? "")
                                        .lineLimit(1)
                                        .font(.system(size: 14.0, weight: .medium))
                                        .foregroundStyle(Color.textHeaders)
                                }
                            Text(MarkdownPayloadParser.inlineText(draft.payload.thumbnail))
                                .lineLimit(Int.max)
                                .foregroundStyle(Color.textHeaders)
                                .font(.system(size: 14))
                        }
                        .padding(.vertical, 12.0)
                    }
                }
            }
        }
    }
}
