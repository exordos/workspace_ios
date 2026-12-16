import XCTest

final class WelcomeLocalizationTests: XCTestCase {
    @MainActor
    func testWelcomeScreenInEnglish() {
        checkWelcomeScreen(language: "en", locale: "en_US", heading: "Welcome",
                           address: "Organization address", add: "Add", publicServer: "Exordos public")
    }

    @MainActor
    func testWelcomeScreenInRussian() {
        checkWelcomeScreen(language: "ru", locale: "ru_RU", heading: "Добро пожаловать",
                           address: "Адрес организации", add: "Добавить", publicServer: "Публичный сервер Exordos")
    }

    @MainActor
    private func checkWelcomeScreen(language: String, locale: String, heading: String,
                                    address: String, add: String, publicServer: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()

        XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[address].exists)
        XCTAssertTrue(app.buttons[add].exists)
        if language == "en" {
            for element in app.descendants(matching: .any).allElementsBoundByIndex {
                let label = element.label
                XCTAssertNil(label.range(of: #"\p{Cyrillic}"#, options: .regularExpression), label)
            }
        }

        app.staticTexts[publicServer].tap()
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "https://workspace.exordos.com")
    }
}
