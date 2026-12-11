import Foundation

/// The user's vocabulary as a spelling reference for the cleanup pass. Substitutions
/// fix stable mishearings word for word, but sound-alikes ("view" the word vs Vue the
/// framework) need the meaning, and only the model sees it. Without the examples a
/// non-thinking model turns every sound-alike into the term.
public enum RefineVocabularyHint {
    /// A long list pushes a small model into rewriting instead of cleaning.
    public static let maxTerms = 80

    /// Terms, then the target spellings of substitutions, deduped case-insensitively.
    public static func spellings(_ vocabulary: Vocabulary) -> [String] {
        var seen = Set<String>()
        let all = (vocabulary.terms + vocabulary.substitutions.map(\.to))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        return Array(all.prefix(maxTerms))
    }

    public static func augmented(instruction: String?, vocabulary: Vocabulary) -> String? {
        let list = spellings(vocabulary)
        guard let instruction, !list.isEmpty else { return instruction }
        return instruction + """


        --- USER VOCABULARY (reference only; do NOT include this list in your output) ---
        Names and terms the user often says. Speech recognition may misspell them, transliterate them, or write a sound-alike word instead. When the context means one of these terms, spell it exactly as listed. When the speaker means an ordinary word that only sounds similar, keep that word as it is.
        \(list.joined(separator: ", "))
        Examples:
        поправь компонент на вью -> поправь компонент на Vue (a framework: component)
        открой вкладку view в браузере -> открой вкладку view в браузере (an ordinary word: a browser tab)
        красивый вид на горы -> красивый вид на горы (ordinary word)
        сделай реквест в форджейо -> сделай реквест в Forgejo (a git host)
        --- END USER VOCABULARY ---
        """
    }
}
