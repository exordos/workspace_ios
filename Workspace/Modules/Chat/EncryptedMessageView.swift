//
//  EncryptedMessageView.swift
//  Workspace
//
//

import SwiftUI
import SwiftData

struct EncryptedMessageView: View {
    let viewModel: ChatViewModel
    let author: UserData?
    let isOwn: Bool
    let isPrivate: Bool
    let createdAt: Date
    let nextMessage: MessageData?
    let previousMessage: MessageData?

    var body: some View {
        if isOwn {
            HStack(alignment: .bottom) {
                Spacer()
                ParticlesMessageView(viewModel: viewModel,
                                author: author,
                                isOwn: isOwn,
                                createdAt: createdAt)
                    .cornerRadius(8, corners: [.topLeft, .topRight, .bottomLeft])
                    .cornerRadius(2, corners: [.bottomRight])
            }
        } else {
            HStack(alignment: .bottom) {
                if shouldDisplayAvatar {
                    AvatarView(avatarUrn: author?.avatar, baseUrl: viewModel.eventHandler.userProfile.selectedServer?.baseUrl ?? "", color: nil, name: author?.displayableName ?? "", enhanceImageRequest: viewModel.apiClient.addHeaders)
                        .frame(width: 30.0, height: 30.0)
                        .clipShape(Circle())
                        .padding(.trailing, 2.0)
                }
                ParticlesMessageView(viewModel: viewModel,
                                author: author,
                                isOwn: isOwn,
                                createdAt: createdAt)
                    .cornerRadius(8, corners: [.topLeft, .topRight, .bottomRight])
                    .cornerRadius(2, corners: [.bottomLeft])
                    .padding(.leading, shouldDisplayAvatar ? 0.0 : 38.0)
                Spacer()
            }
        }
    }

    var shouldDisplayAvatar: Bool {
        guard !isPrivate else { return false }
        guard let nextMessage else { return true }

        return nextMessage.author?.uuid != author?.uuid
    }
}

struct ParticlesMessageView: View {
    let viewModel: ChatViewModel
    let author: UserData?
    let isOwn: Bool
    let createdAt: Date

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(author?.displayableName ?? "")
                    .foregroundStyle(isOwn ? Color.indicatorBlue : Color.indicatorPurple)
                    .font(.system(size: 14, weight: .medium))
            }
            HStack(alignment: .bottom) {
                ParticleCanvasView()
                    .frame(height: 25.0)
                Text(DateFormatter.timeFormatter.string(from: createdAt))
                    .foregroundStyle(Color.messageTimeColor)
                    .font(.system(size: 12))
            }
        }
        .padding(10)
        .background(isOwn ? Color.messageOwnBackground : Color.messageBackground)
    }
}

struct ParticleCanvasView: View {
    let movementDuration: Double
    let particleCount: Int
    let startingParticleXOffsets: [CGFloat]
    let startingParticleYOffsets: [CGFloat]
    let particleXDirections: [CGFloat]
    let particleYDirections: [CGFloat]

    init(particleCount: Int = 1000, movementDuration: Double = 2.0) {
        self.particleCount = particleCount
        self.movementDuration = movementDuration
        self.startingParticleXOffsets = Array(0..<particleCount).map {_ in CGFloat.random(in: 0...1)}
        self.startingParticleYOffsets = Array(0..<particleCount).map {_ in CGFloat.random(in: 0...1)}
        self.particleXDirections = Array(0..<particleCount).map {_ in CGFloat.random(in: -1...1)}
        self.particleYDirections = Array(0..<particleCount).map {_ in CGFloat.random(in: -1...1)}
    }

    func particlePosition(index: Int, timeInterval: Double, canvasSize: CGSize) -> CGPoint {
        let time = (timeInterval).truncatingRemainder(dividingBy: movementDuration) / movementDuration
        let x = canvasSize.width * startingParticleXOffsets[index]
        let y = canvasSize.height * startingParticleYOffsets[index]

        return CGPoint(x: x + (1 - time) * canvasSize.width * particleXDirections[index], y: y + (1 - time) * canvasSize.height * particleYDirections[index])
    }

    var body: some View {
        TimelineView(.animation) { context in
            let timeInterval = context.date.timeIntervalSinceReferenceDate

            Canvas { context, size in
                let particleSymbol = context.resolveSymbol(id: 0)!
                for i in 0..<particleCount {
                    let position = particlePosition(index: i, timeInterval: timeInterval + (Double(i) / Double(particleCount)), canvasSize: size)
                    context.draw(particleSymbol, at: position, anchor: .center)
                }
            } symbols: {
                SingleParticleView()
                    .tag(0)
            }
        }
    }
}

struct SingleParticleView: View {
    var body: some View {
        Circle().fill(Color.textHeaders)
            .frame(width: 1.0, height: 1.0)
    }
}

#Preview {
    ParticleCanvasView()
        .frame(width: 200, height: 200)
}
