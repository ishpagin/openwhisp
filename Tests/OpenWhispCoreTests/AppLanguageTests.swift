import XCTest
@testable import OpenWhispCore

final class AppLanguageTests: XCTestCase {
    func testPreselectsRussianOnlyWhenRussianComesFirst() {
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["ru-RU", "en-US"]), .russian)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["ru"]), .russian)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["RU_ru"]), .russian)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["en-US", "ru-RU"]), .english)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["de-DE"]), .english)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: ["rue"]), .english)
        XCTAssertEqual(AppLanguage.preselected(preferredLanguages: []), .english)
    }

    func testCurrentReadsTheFirstLocalization() {
        XCTAssertEqual(AppLanguage.current(localizations: ["ru"]), .russian)
        XCTAssertEqual(AppLanguage.current(localizations: ["en"]), .english)
    }

    func testSettingsValues() {
        XCTAssertEqual(AppLanguage.russian.appleLanguages, ["ru"])
        XCTAssertEqual(AppLanguage.english.appleLanguages, ["en"])
        XCTAssertEqual(AppLanguage.russian.dictationLanguage, "ru")
        XCTAssertEqual(AppLanguage.english.dictationLanguage, "en")
    }

    func testEngineChoice() {
        XCTAssertEqual(AppLanguage.russian.transcriptionEngine(current: "parakeet", defaultEngine: "parakeet"), "gigaam")
        XCTAssertEqual(AppLanguage.english.transcriptionEngine(current: "whisperKit", defaultEngine: "parakeet"), "whisperKit")
        XCTAssertEqual(AppLanguage.english.transcriptionEngine(current: "gigaam", defaultEngine: "parakeet"), "parakeet")
    }
}
