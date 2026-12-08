import Foundation
import Testing
@testable import Workspace

struct MessengerLocalizationTests {
    @Test(arguments: ["en", "ru"])
    func messengerLabels(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for (key, english) in [
            ("Мессенджер", "Messenger"), ("Звонок", "Call"), ("Участники", "Members"),
            ("Позвонить", "Call"), ("Настройки", "Settings"), ("Поделиться", "Share"),
            ("В сети", "Online"), ("Не в сети", "Offline")
        ] {
            #expect(bundle.localizedString(forKey: key, value: nil, table: nil) == (language == "en" ? english : key))
        }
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
