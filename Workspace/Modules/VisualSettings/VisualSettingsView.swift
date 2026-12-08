//
//  VisualSettingsView.swift
//  Workspace
//
//  
//

import SwiftUI
import Combine


struct VisualSettingsView: View {

    var viewModel: VisualSettingsViewModel

    var body: some View {
        VStack {
            HStack {
                Image("streamOrder")
                Text("Порядок стримов и топиков")
                    .foregroundStyle(Color.textHeaders)
                    .font(.system(size: 14))
                Spacer()
            }
            .padding(.horizontal, 12.0)
            VStack(spacing: .zero) {
                HStack {
                    Text("По последнему сообщению")
                        .foregroundStyle(Color.textAdditional50)
                        .font(.system(size: 14.0))
                        .padding(.vertical, 12.0)
                    Spacer()
                    if (viewModel.userProfile.streamOrdering == .last) {
                        Image("check")
                            .foregroundStyle(Color.primary)
                    }
                }
                .padding(.horizontal, 12.0)
                .onTapGesture {
                    viewModel.userProfile.streamOrdering = .last
                }
                Divider()
                    .padding(.horizontal, 12.0)
                HStack {
                    Text("Сначала непрочитанные")
                        .foregroundStyle(Color.textAdditional50)
                        .font(.system(size: 14.0))
                        .padding(.vertical, 12.0)
                    Spacer()
                    if (viewModel.userProfile.streamOrdering == .unreadFirst) {
                        Image("check")
                            .foregroundStyle(Color.primary)
                    }
                }
                .padding(.horizontal, 12.0)
                .onTapGesture {
                    viewModel.userProfile.streamOrdering = .unreadFirst
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.line10, lineWidth: 1.0)
            )
            .padding(.horizontal, 12.0)
            Spacer()
        }
        .navigationTitle("Внешний вид")
    }
}
