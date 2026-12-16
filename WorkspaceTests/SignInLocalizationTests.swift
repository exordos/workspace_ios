import Foundation
import Testing

struct SignInLocalizationTests {
    @Test(arguments: ["en", "ru"])
    func signInAndProjectSelection(language: String) throws {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for (key, russian) in [
            ("Username", "Логин"),
            ("Password", "Пароль"),
            ("Sign In", "Войти"),
            ("Leave Organization", "Выйти из организации"),
            ("Incorrect username or password.", "Неправильный логин или пароль"),
            ("Enter your code", "Введите код"),
            ("Incorrect code.", "Код введён неверно"),
            ("Select a project", "Выберите проект"),
            ("No projects available.\nContact your administrator.", "Проектов нет,\nобратитесь к администратору")
        ] {
            let text = bundle.localizedString(forKey: key, value: "<missing>", table: nil)
            #expect(text == (language == "en" ? key : russian))
        }
    }
}
