//
//  MarkdownMessageView.swift
//  Workspace
//
//

import SwiftUI
import SwiftData
import Kingfisher
import EmojiData

struct MarkdownMessageView: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let isPrivate: Bool
    let createdAt: Date
    let reactions: [String: Int]
    let currentJitsiBaseUrl: String
    let nextMessage: MessageData?
    let previousMessage: MessageData?
    let enhanceImageUrl: (String) -> String
    let enhanceImageRequest: (URLRequest) -> URLRequest
    let onTapOnCallView: (String) -> Void

    var body: some View {
        if isOwn {
            HStack(alignment: .bottom) {
                Spacer()
                VStack(alignment: .leading) {
                    ContentMessageView(viewModel: viewModel,
                                       content: content,
                                       author: author,
                                       isOwn: isOwn,
                                       createdAt: createdAt,
                                       currentJitsiBaseUrl: currentJitsiBaseUrl,
                                       enhanceImageUrl: enhanceImageUrl,
                                       enhanceImageRequest: enhanceImageRequest,
                                       onTapOnCallView: onTapOnCallView)
                    .cornerRadius(8, corners: [.topLeft, .topRight, .bottomLeft])
                    .cornerRadius(2, corners: [.bottomRight])
                    HStack {    
                        ForEach(Array(reactions.keys), id: \.self) { key in
                            MessageReactionView(reaction: String(key), count: reactions[key], hasOwn: false)
                        }
                    }
                }
            }
        } else {
            HStack(alignment: .bottom) {
                if shouldDisplayAvatar {
                    AvatarView(avatarUrn: author?.avatar, baseUrl: viewModel.eventHandler.userProfile.selectedServer?.baseUrl ?? "", color: nil, name: author?.displayableName ?? "", enhanceImageRequest: viewModel.apiClient.addHeaders)
                        .frame(width: 30.0, height: 30.0)
                        .clipShape(Circle())
                        .padding(.trailing, 2.0)
                }
                VStack(alignment: .leading) {
                    ContentMessageView(viewModel: viewModel,
                                       content: content,
                                       author: author,
                                       isOwn: isOwn,
                                       createdAt: createdAt,
                                       currentJitsiBaseUrl: currentJitsiBaseUrl,
                                       enhanceImageUrl: enhanceImageUrl,
                                       enhanceImageRequest: enhanceImageRequest,
                                       onTapOnCallView: onTapOnCallView)
                    .cornerRadius(8, corners: [.topLeft, .topRight, .bottomRight])
                    .cornerRadius(2, corners: [.bottomLeft])
                    HStack {
                        ForEach(Array(reactions.keys), id: \.self) { key in
                            MessageReactionView(reaction: String(key), count: reactions[key], hasOwn: false)
                        }
                    }
                }
                .padding(.leading, shouldHaveLeadingPadding ? 38.0 : 0.0)
                Spacer()
            }
        }
    }

    var shouldDisplayAvatar: Bool {
        guard !isPrivate else { return false }
        guard let nextMessage else { return true }

        return nextMessage.author?.uuid != author?.uuid
    }

    var shouldHaveLeadingPadding: Bool {
        guard !isPrivate else { return false }
        guard let nextMessage else { return false }

        return nextMessage.author?.uuid == author?.uuid
    }
}

struct MessageReactionView: View {

    let reaction: String
    let count: Int?
    let hasOwn: Bool

    var body: some View {
        HStack {
            Text(EmojiData.emoji(fromShortName: reaction)?.character ?? EmojiData.emoji(fromShortName: reaction.replacingOccurrences(of: "_", with: ""))?.character ?? reaction)
            if let count {
                Text("\(count)")
                    .font(.system(size: 14.0))
                    .foregroundStyle(Color.textHeaders)
            }
        }
        .padding(.horizontal, 8.0)
        .padding(.vertical, 6.0)
        .background(hasOwn ? Color.primary : Color.cardBackgroundActive)
        .clipShape(RoundedRectangle(cornerRadius: 100.0))
    }
}

struct ContentMessageView: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let createdAt: Date
    let currentJitsiBaseUrl: String
    let enhanceImageUrl: (String) -> String
    let enhanceImageRequest: (URLRequest) -> URLRequest
    let onTapOnCallView: (String) -> Void

    var body: some View {
        if content.contains(currentJitsiBaseUrl) {
            let roomName = content.split(separator: "/").last.map(String.init) ?? ""
            CallMessageView(createdAt: createdAt,
                            roomName: roomName,
                            onTapOnCallView: onTapOnCallView)
        } else {
            TextMessageView(viewModel: viewModel,
                            content: content,
                            author: author,
                            isOwn: isOwn,
                            createdAt: createdAt)
        }
    }
}

struct TextMessageView: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let createdAt: Date

    var body: some View {
        VStack(alignment: .trailing) {
            TextMessageBase(viewModel: viewModel, content: content, author: author, isOwn: isOwn, initialMessageCreatedAt: createdAt)
            HStack(alignment: .bottom) {
                Text(DateFormatter.timeFormatter.string(from: createdAt))
                    .foregroundStyle(Color.messageTimeColor)
                    .font(.system(size: 12))
            }
        }
        .padding(10)
        .background(isOwn ? Color.messageOwnBackground : Color.messageBackground)
    }
}

struct TextMessageBase: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let initialMessageCreatedAt: Date

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(author?.displayableName ?? "")
                    .foregroundStyle(isOwn ? Color.indicatorBlue : Color.indicatorPurple)
                    .font(.system(size: 14, weight: .medium))
            }
            TextMessageContent(viewModel: viewModel, content: content, author: author, isOwn: isOwn, initialMessageCreatedAt: initialMessageCreatedAt)
        }
    }
}

struct TextMessageContent: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let initialMessageCreatedAt: Date

    var body: some View {
            let messageParts = MarkdownPayloadParser.parse(content)
        VStack(alignment: .leading) {
            ForEach(messageParts, id: \.self) { messagePart in
                switch messagePart {
                case let .image(fileName: fileName, urn: urn):
                    if let avatarUrlString = UrnParser.parse(urn: urn, baseUrl: viewModel.eventHandler.userProfile.selectedServer?.baseUrl ?? ""), let avatarUrl = URL(string: avatarUrlString) {
                        KFImage(avatarUrl)
                            .requestModifier(AnyModifier { request in
                                let modifiedRequest = viewModel.apiClient.addHeaders(to: request)
                                return modifiedRequest
                            })
                            .resizable()
                            .scaledToFill()
                    } else {
                        Text(fileName)
                    }
                case let .file(fileName: fileName, uuid: uuid):
                    Text(fileName)
                case let .sticker(fileName: fileName, urn: urn):
                    StickerAssembly().assemble(with: UrnParser.parse(urn: urn, baseUrl: viewModel.eventHandler.userProfile.selectedServer?.baseUrl ?? "") ?? "", responseData: nil)
                case let .quote(displayName: displayName, uuid: uuid, text: text):
                    QuotedMessagePartView(viewModel: viewModel, content: content, author: author, isOwn: isOwn, quotedMessageUuid: uuid, initialMessageCreatedAt: initialMessageCreatedAt)
                case let .plainText(text: text):
                    Text(MarkdownPayloadParser.inlineText(text))
                        .lineLimit(Int.max)
                        .foregroundStyle(Color.textHeaders)
                        .font(.system(size: 14))
                }
            }
        }
    }
}

struct CallMessageView: View {
    let createdAt: Date
    let roomName: String
    let onTapOnCallView: (String) -> Void

    var body: some View {
        VStack(alignment: .trailing) {
            HStack {
                Text("Call")
                    .foregroundStyle(Color.indicatorGreen)
                    .font(.system(size: 14, weight: .medium))
                Text(roomName)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(Color.textHeaders)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12.0)
                Image(systemName: "phone.fill")
                    .foregroundStyle(Color.indicatorGreen)
            }
            HStack(alignment: .bottom) {
                Text(DateFormatter.timeFormatter.string(from: createdAt))
                    .foregroundStyle(Color.messageTimeColor)
                    .font(.system(size: 12))
            }
        }
        .onTapGesture {
            onTapOnCallView(roomName)
        }
        .padding(10)
        .background(Color.messageActiveCallBackground)
    }
}

struct QuotedMessagePartView: View {
    let viewModel: ChatViewModel
    let content: String
    let author: UserData?
    let isOwn: Bool
    let quotedMessageUuid: String
    let initialMessageCreatedAt: Date

    @Query var messages: [MessageData]
    @Query var referenceMessages: [ReferenceMessageData]

    init(viewModel: ChatViewModel, content: String, author: UserData?, isOwn: Bool, quotedMessageUuid: String, initialMessageCreatedAt: Date) {
        self.viewModel = viewModel
        self.content = content
        self.author = author
        self.isOwn = isOwn
        self.quotedMessageUuid = quotedMessageUuid
        self.initialMessageCreatedAt = initialMessageCreatedAt

        let predicate = #Predicate<MessageData> { message in
            message.uuid == quotedMessageUuid
        }
        _messages = Query(filter: predicate)

        let referencePredicate = #Predicate<ReferenceMessageData> { message in
            message.uuid == quotedMessageUuid
        }
        _referenceMessages = Query(filter: referencePredicate)
    }

    var body: some View {
        let messageData = messages.first { $0.uuid == quotedMessageUuid }
        let referenceMessageData = referenceMessages.first { $0.uuid == quotedMessageUuid }
        let messageUIO: MessageUIO? = if let messageData {
            MessageUIO(with: messageData)
        } else if let referenceMessageData {
            MessageUIO(from: referenceMessageData)
        } else {
            nil
        }

        if let messageUIO, messageUIO.createdAt < initialMessageCreatedAt, let messageContent = viewModel.messageContent(from: messageUIO) {
            VStack(alignment: .leading) {
                Text(messageUIO.authorName ?? String(localized: "Quoted message"))
                    .foregroundStyle(Color.indicatorOrange)
                    .font(.system(size: 12.0))
                    .lineLimit(1)
                TextMessageContent(viewModel: viewModel, content: messageContent, author: author, isOwn: isOwn, initialMessageCreatedAt: messageUIO.createdAt)
            }
            .padding(8.0)
            .background(isOwn ? Color.messageOwnSelectedBg : Color.messageBackground)
            .referenced()
        }
    }
}

extension View {
    func referenced() -> some View {
        modifier(ReferenceModifier())
    }
}

struct ReferenceModifier : ViewModifier {

    func body(content: Content) -> some View {
        content
            .padding(.leading, 2)
            .background(Color.indicatorOrange, in: RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape( RoundedCorner(radius: radius, corners: corners) )
    }
}

enum MarkdownPayloadParser {
    // User messages can exactly match a UI key. Parse formatting without looking up a translation.
    static func inlineText(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private static let imageRegex = try! NSRegularExpression(
        pattern: #"!\[((?:\\.|[^\]\\])*)\]\((urn:image:[^)]+)\)"#
    )
    private static let stickerRegex = try! NSRegularExpression(
        pattern: #"!\[((?:\\.|[^\]\\])*)\]\((urn:sticker:[^)]+)\)"#
    )
    private static let fileRegex = try! NSRegularExpression(
        pattern: #"!\[((?:\\.|[^\]\\])*)\]\(urn:file:([^)]+)\)"#
    )
    private static let quoteRegex = try! NSRegularExpression(
        pattern: #"\[((?:\\.|[^\]\\])*)\]\(urn:quote:([0-9a-fA-F-]{36})(?:\?text=([^\s)&#]+))?\)"#
    )
    private static let unescapeRegex = try! NSRegularExpression(pattern: #"\\(.)"#)
    static func parse(_ content: String) -> [MessagePart] {
        let input = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return [] }
        var elements: [MessagePart] = []
        var index = input.startIndex
        while index < input.endIndex {
            guard let next = findNextSpecial(in: input, from: index) else {
                appendPlainText(to: &elements, raw: String(input[index...]))
                break
            }
            if next.start > index {
                appendPlainText(to: &elements, raw: String(input[index..<next.start]))
            }
            elements.append(next.element)
            index = next.end
        }
        return elements
    }

    static func text(_ content: String) -> String {
        let input = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return "" }
        var elements: [MessagePart] = []
        var index = input.startIndex
        while index < input.endIndex {
            guard let next = findNextSpecial(in: input, from: index) else {
                appendPlainText(to: &elements, raw: String(input[index...]))
                break
            }
            if next.start > index {
                appendPlainText(to: &elements, raw: String(input[index..<next.start]))
            }
            elements.append(next.element)
            index = next.end
        }
        let textElements = elements.compactMap {
            switch $0 {
            case let .plainText(text):
                return text
            default:
                return nil
            }
        }

        return textElements.last ?? content
    }

    private static func appendPlainText(to elements: inout [MessagePart], raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            elements.append(.plainText(text: text))
        }
    }
    private struct SpecialMatch {
        let start: String.Index
        let end: String.Index
        let element: MessagePart
    }
    private static func findNextSpecial(in input: String, from fromIndex: String.Index) -> SpecialMatch? {
        var searchIndex = fromIndex
        while searchIndex < input.endIndex {
            let image = firstMatch(of: imageRegex, in: input, from: searchIndex)
            let sticker = firstMatch(of: stickerRegex, in: input, from: searchIndex)
            let file = firstMatch(of: fileRegex, in: input, from: searchIndex)
            let quote = firstMatch(of: quoteRegex, in: input, from: searchIndex)
            var candidates: [SpecialMatch] = []
            if let image {
                candidates.append(
                    SpecialMatch(
                        start: image.range.lowerBound,
                        end: image.range.upperBound,
                        element: .image(
                            fileName: unescape(image.group(1, in: input)),
                            urn: image.group(2, in: input)
                        )
                    )
                )
            }
            if let sticker {
                candidates.append(
                    SpecialMatch(
                        start: sticker.range.lowerBound,
                        end: sticker.range.upperBound,
                        element: .sticker(
                            fileName: unescape(sticker.group(1, in: input)),
                            urn: sticker.group(2, in: input)
                        )
                    )
                )
            }
            if let file {
                candidates.append(
                    SpecialMatch(
                        start: file.range.lowerBound,
                        end: file.range.upperBound,
                        element: .file(
                            fileName: unescape(file.group(1, in: input)),
                            uuid: file.group(2, in: input)
                        )
                    )
                )
            }
            if let quote {
                let encoded = quote.group(3, in: input)
                if let selectedText = encoded.removingPercentEncoding {
                    candidates.append(
                        SpecialMatch(
                            start: quote.range.lowerBound,
                            end: quote.range.upperBound,
                            element: .quote(
                                displayName: unescape(quote.group(1, in: input)),
                                uuid: quote.group(2, in: input),
                                text: selectedText
                            )
                        )
                    )
                }
            }
            guard let next = candidates.min(by: { $0.start < $1.start }) else {
                return nil
            }
            let literals = [findCodeBlock(in: input, from: searchIndex), findInlineCode(in: input, from: searchIndex)]
                .compactMap { $0 }
            if let literal = literals.min(by: { $0.start < $1.start }),
               literal.start <= next.start {
                searchIndex = literal.end
                continue
            }
            return next
        }
        return nil
    }

    private static func findCodeBlock(in input: String, from fromIndex: String.Index) -> SpecialMatch? {
        let openingRegex = try! NSRegularExpression(
            pattern: #"(?m)^(`{3,}|~{3,})[^\r\n]*\r?\n"#
        )
        guard let opening = firstMatch(of: openingRegex, in: input, from: fromIndex) else {
            return nil
        }
        let fence = opening.group(1, in: input)
        let fenceChar = String(fence.first!)
        let closingRegex = try! NSRegularExpression(
            pattern: #"(?m)^\#(fenceChar){\#(fence.count),}[ \t]*(?:\r?\n|$)"#
        )
        let afterOpening = opening.range.upperBound
        let closing = firstMatch(of: closingRegex, in: input, from: afterOpening)
        let end = closing?.range.upperBound ?? input.endIndex
        return SpecialMatch(
            start: opening.range.lowerBound,
            end: end,
            element: .plainText(text: String(input[opening.range.lowerBound..<end]))
        )
    }
    private static func findInlineCode(in input: String, from fromIndex: String.Index) -> SpecialMatch? {
        let openingRegex = try! NSRegularExpression(pattern: #"`+"#)
        guard let opening = firstMatch(of: openingRegex, in: input, from: fromIndex) else {
            return nil
        }
        let ticks = opening.group(0, in: input)
        let closingRegex = try! NSRegularExpression(
            pattern: #"(?<!`)`{\#(ticks.count)}(?!`)"#
        )
        guard let closing = firstMatch(of: closingRegex, in: input, from: opening.range.upperBound) else {
            return nil
        }
        let end = closing.range.upperBound
        return SpecialMatch(
            start: opening.range.lowerBound,
            end: end,
            element: .plainText(text: String(input[opening.range.lowerBound..<end]))
        )
    }
    // MARK: - Helpers
    struct RegexMatch {
        let range: Range<String.Index>
        let nsMatch: NSTextCheckingResult
    }
    private static func firstMatch(
        of regex: NSRegularExpression,
        in input: String,
        from fromIndex: String.Index
    ) -> RegexMatch? {
        let nsRange = NSRange(fromIndex..<input.endIndex, in: input)
        guard let match = regex.firstMatch(in: input, options: [], range: nsRange),
              let range = Range(match.range, in: input) else {
            return nil
        }
        return RegexMatch(range: range, nsMatch: match)
    }
    private static func unescape(_ value: String) -> String {
        let nsRange = NSRange(value.startIndex..<value.endIndex, in: value)
        return unescapeRegex.stringByReplacingMatches(
            in: value,
            options: [],
            range: nsRange,
            withTemplate: "$1"
        )
    }
}
private extension NSTextCheckingResult {
    func group(_ index: Int, in string: String) -> String {
        guard numberOfRanges > index,
              let range = Range(range(at: index), in: string) else {
            return ""
        }
        return String(string[range])
    }
}
private extension MarkdownPayloadParser.RegexMatch {
    func group(_ index: Int, in string: String) -> String {
        nsMatch.group(index, in: string)
    }
}
