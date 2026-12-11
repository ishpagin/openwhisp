import XCTest
@testable import OpenWhispCore

final class RefineVocabularyHintTests: XCTestCase {

    private let vocab = Vocabulary(
        terms: ["Vue", "Nuxt", " ", "vue"],
        substitutions: [
            .init(from: "Naxt View", to: "Nuxt Vue"),
            .init(from: "Форджедже", to: "Forgejo"),
            .init(from: "клауд ко", to: "Claude Code"),
            .init(from: "клауд код", to: "Claude Code"),
        ])

    func testSpellingsAreTermsThenSubstitutionTargetsDeduped() {
        XCTAssertEqual(RefineVocabularyHint.spellings(vocab), ["Vue", "Nuxt", "Nuxt Vue", "Forgejo", "Claude Code"])
    }

    func testSpellingsAreCapped() {
        let many = Vocabulary(terms: (0..<200).map { "t\($0)" }, substitutions: [])
        XCTAssertEqual(RefineVocabularyHint.spellings(many).count, RefineVocabularyHint.maxTerms)
    }

    func testAugmentedAppendsTheListAndTheSoundAlikeRule() {
        let out = RefineVocabularyHint.augmented(instruction: "Fix punctuation.", vocabulary: vocab) ?? ""
        XCTAssertTrue(out.hasPrefix("Fix punctuation."))
        XCTAssertTrue(out.contains("Vue, Nuxt, Nuxt Vue, Forgejo, Claude Code"))
        XCTAssertTrue(out.contains("sound-alike"))
        XCTAssertTrue(out.contains("вкладку view в браузере"))
    }

    func testNothingToAddLeavesTheInstructionAlone() {
        XCTAssertEqual(RefineVocabularyHint.augmented(instruction: "x", vocabulary: .empty), "x")
        XCTAssertNil(RefineVocabularyHint.augmented(instruction: nil, vocabulary: vocab))
    }
}
