//
//  PartialLoaderView.swift
//  Workspace
//
//

import SwiftUI

struct PartialLoaderView: View {

    @State var isAnimating = false
    @State var showLoader = false

    var body: some View {
        ZStack {
            if showLoader {
                Color.white.opacity(0.7)
                    .frame(width: 40.0, height: 40.0)
                    .clipShape(RoundedRectangle(cornerRadius: 8.0))
                Image("loader")
                    .rotationEffect(Angle(radians: self.isAnimating ? 2 * .pi : .zero))
                    .animation(
                        .easeInOut(duration: 1.0)
                        .repeatForever(autoreverses: false),
                        value: UUID()
                    )
                    .onAppear {
                        self.isAnimating = true
                    }
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                self.showLoader = true
            }
        }
        .ignoresSafeArea(.all)
    }
}

struct PartialLoadingView: ViewModifier {

    var isLoading: Bool

    func body(content: Content) -> some View {
        ZStack {
            content
            if isLoading {
                PartialLoaderView()
            }
        }
    }
}
