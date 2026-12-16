import Foundation
import Testing
@testable import Workspace

struct MessengerLocalizationTests {
    @Test(arguments: ["en", "ru"])
    func messengerLabels(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for (key, russian) in [
            ("Messenger", "Мессенджер"), ("Call", "Звонок"), ("Members", "Участники"),
            ("Settings", "Настройки"), ("Share", "Поделиться"),
            ("Online", "В сети"), ("Offline", "Не в сети"),
            ("Inbox", "Входящие"), ("Mentions", "Упоминания"), ("Drafts", "Черновики"),
            ("Chat Folders", "Отображение папок"), ("User ID", "ID пользователя"),
            ("Report", "Пожаловаться"), ("Choose a Reason", "Выберите причину"),
            ("No messages", "Сообщений нет"), ("Request Key", "Запросить ключ"),
            ("Encrypted message", "Зашифрованное сообщение"), ("Appearance", "Внешний вид")
        ] {
            let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
            #expect(text == (language == "en" ? key : russian))
        }
        let call = bundle.localizedString(forKey: "call.action", value: "<missing>", table: nil)
        #expect(call == (language == "en" ? "Call" : "Позвонить"))
    }

    @MainActor
    @Test func reportReasonsAndMessagePreviewsUseTheAppLanguage() {
        let russian = Bundle.main.preferredLocalizations.first == "ru"
        let reasons = ReportRequest.Reason.allCases.map { $0.description }
        #expect(reasons == (russian
            ? ["Спам", "Мошенничество", "Непристойное поведение", "Недопустимый контент", "Другое"]
            : ["Spam", "Fraud", "Harassment", "Inappropriate Content", "Other"]))

        let stored = MessagePayload.keyAnnounced(.init(kind: .keyAnnounced, keyUuid: "key"))
        let received = MessageResponseData(
            uuid: "message", updatedAt: .now, createdAt: .now, streamUuid: "stream", topicUuid: "topic",
            payload: .keyAnnounced(.init(kind: .keyAnnounced, keyUuid: "key")),
            isOwn: false, authorUuid: "author", reactions: [:]
        )
        let expected = russian ? "Ключ шифрования обновлён" : "Encryption key updated"
        #expect(stored.thumbnail == expected)
        #expect(received.thumbnail == expected)
    }

    @MainActor
    @Test func userContentKeepsItsLanguageAndFormatting() {
        for text in ["Settings", "call.action", "Настройки"] {
            let message = MessagePayload.markdown(.init(kind: .markdown, content: text))
            #expect(String(MarkdownPayloadParser.inlineText(message.thumbnail).characters) == text)
        }
        let formatted = MarkdownPayloadParser.inlineText("**Inbox**\nDrafts")
        #expect(String(formatted.characters) == "Inbox\nDrafts")
    }

    @Test(arguments: ["en", "ru"])
    func encryptionKeyMessagesKeepNamesAndDevice(language: String) {
        let sender = "Alex"
        let recipient = "Sam"
        let device = "Phone 1"
        let locale = Locale(identifier: language)
        let request = LocalizedStringResource("\(sender) requested an encryption key for \(device).", locale: locale)
        let grant = LocalizedStringResource("\(sender) sent an encryption key to \(recipient) for \(device).", locale: locale)
        #expect(String(localized: request) == (language == "en"
            ? "Alex requested an encryption key for Phone 1."
            : "Alex запросил ключ шифрования для устройства Phone 1."))
        #expect(String(localized: grant) == (language == "en"
            ? "Alex sent an encryption key to Sam for Phone 1."
            : "Alex отправил ключ шифрования Sam для устройства Phone 1."))
    }

    @Test func memberCounts() {
        for (language, count, online, expected) in [
            ("en", 1, 0, "1 member, 0 online"),
            ("en", 6, 2, "6 members, 2 online"),
            ("ru", 1, 1, "1 участник, 1 онлайн"),
            ("ru", 3, 2, "3 участника, 2 онлайн"),
            ("ru", 12, 0, "12 участников, 0 онлайн")
        ] {
            let resource = LocalizedStringResource("\(count) members, \(online) online", locale: Locale(identifier: language))
            #expect(String(localized: resource) == expected)
        }
    }
}
