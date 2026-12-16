//
//  StickerView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine
import SDWebImageSwiftUI
import SDWebImageWebPCoder

struct StickerView: View {

    @ObservedObject var viewModel: StickerViewModel

    var body: some View {
        switch viewModel.loadingState {
        case .loaded:
            if let responseData = viewModel.responseData, let url = URL(string: viewModel.addBaseUrl(to: responseData.media.url)) {
                AnimatedImage(
                    url: url,
                    context: [
                        .downloadRequestModifier: SDWebImageDownloaderRequestModifier(
                            headers: viewModel.authorizationHeaders()
                        )
                    ]
                )
                .indicator(.activity)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 150.0)
            } else {
                ZStack {
                    Color.messageBackground
                    PartialLoaderView()
                }
                .frame(width: 85, height: 85)
            }
        default:
            ZStack {
                Color.messageBackground
                PartialLoaderView()
            }
            .frame(width: 85, height: 85)
        }
    }
}
