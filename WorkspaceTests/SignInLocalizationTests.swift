import Foundation
import Testing

struct SignInLocalizationTests {
    @Test(arguments: ["en", "ru"])
    func signInAndProjectSelection(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for (key, english) in [
            ("Логин", "Username"),
            ("Пароль", "Password"),
            ("Войти", "Sign In"),
            ("Выйти из организации", "Leave Organization"),
            ("Неправильный логин или пароль", "Incorrect username or password."),
            ("Введите код", "Enter your code"),
            ("Код введён неверно", "Incorrect code."),
            ("Выберите проект", "Select a project"),
            ("Проектов нет,\nобратитесь к администратору", "No projects available.\nContact your administrator.")
        ] {
            let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
            #expect(text == (language == "en" ? english : key))
        }
    }
}
