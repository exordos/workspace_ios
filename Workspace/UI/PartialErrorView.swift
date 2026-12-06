//
//  PartialErrorView.swift
//  Workspace
//
//

import SwiftUI

struct PartialErrorView: View {
    
    private struct Appearance {
        static let cornerRadius: CGFloat = 12.0
        static let padding: EdgeInsets = .init(top: 8.0, leading: 16.0, bottom: 16.0, trailing: 8.0)
        static let textAdditionalPadding: CGFloat = 4.0
    }

    let viewModel: ScreenErrorViewModel

    var body: some View {
        HStack(alignment: .center) {
            Image("warning")
                .foregroundColor(.primary)
            VStack(alignment: .leading, spacing: 2.0) {
                Text("Не удалось обновить данные")
                    .foregroundColor(Color.textHeaders)
                    .font(.system(size: 14.0))
                Text("Проверьте подключение")
                    .foregroundColor(Color.textAdditional30)
                    .font(.system(size: 14.0))
            }
            Spacer()
            Button {
                viewModel.actionToRepeat()
            } label: {
                Text("Повторить")
                    .foregroundColor(.primary)
                    .font(.system(size: 14.0))
            }

        }
        .padding(Appearance.padding)
        .background(Color.init(hex: "FFE4D3"))
        .clipShape(RoundedRectangle(cornerRadius: Appearance.cornerRadius))
    }
}

struct PartialErrorViewModifier: ViewModifier {

    @Binding var errorViewModel: ScreenErrorViewModel?

    func body(content: Content) -> some View {
        ZStack {
            content
            if let errorViewModel = errorViewModel {
                VStack {
                    PartialErrorView(viewModel: errorViewModel)
                        .padding(12.0)
                    Spacer()
                }
            }
        }
    }
}
