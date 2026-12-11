import Foundation

/// Static, code-defined catalog of OpenWhisp's user-facing features for the
/// "Tips & Commands" cheat sheet, the onboarding "What's next" card, and the
/// rotating first-run overlay hints (MAK-25).
///
/// Foundation-only so it lives in OpenWhispCore and is unit-tested independently of
/// AppKit/SwiftUI — the menu window, onboarding card, and overlay just render these
/// values. The content is a TRUTH CONTRACT, mirroring the changelog's `availability`
/// rule: every entry here describes only what the running app actually does today,
/// and every Settings path is the real one. Nothing aspirational — if a feature
/// isn't wired, it doesn't appear here (it goes in the changelog as `coming-soon`).
enum TipsCatalog {

    // MARK: - Cheat-sheet groups

    /// A named group of related cheat-sheet rows (e.g. "Voice editing", "Formatting").
    struct Group: Equatable {
        let title: String
        /// One short line describing what the group is for.
        let subtitle: String
        let rows: [Row]
    }

    /// One cheat-sheet row: a thing you can do, how to invoke it, and where to turn
    /// it on if it's off by default.
    struct Row: Equatable {
        /// What you say or do — the invocation ("say “scratch that”", "double-tap Fn").
        let invocation: String
        /// The plain result / what it does.
        let effect: String
        /// The real Settings path to enable/configure it, or nil if always on.
        let settingsPath: String?
    }

    /// The full cheat sheet, grouped. Sourced from the shipped feature set
    /// (changelog `availability: "live"` entries + the Settings panes). Order is
    /// roughly most-reached-for first.
    static let groups: [Group] = [
        Group(
            title: String(localized: "Voice editing"),
            subtitle: String(localized: "Fix a misspoken phrase without deleting and re-dictating (Preview mode, on-device, no AI)."),
            rows: [
                Row(invocation: String(localized: "say “scratch that”"),
                    effect: String(localized: "Drops the last thing you said."),
                    settingsPath: String(localized: "Settings › Output › Delivery → “Preview, then insert”; “Spoken edit commands” on")),
                Row(invocation: String(localized: "say “delete last word”"),
                    effect: String(localized: "Removes the last word."),
                    settingsPath: nil),
                Row(invocation: String(localized: "say “delete last sentence”"),
                    effect: String(localized: "Removes the last sentence."),
                    settingsPath: nil),
                Row(invocation: String(localized: "say “new paragraph” / “new line”"),
                    effect: String(localized: "Inserts a paragraph or line break."),
                    settingsPath: nil),
                Row(invocation: String(localized: "say “undo”"),
                    effect: String(localized: "Reverses the last voice edit."),
                    settingsPath: nil),
            ]
        ),
        Group(
            title: String(localized: "Hands-free dictation"),
            subtitle: String(localized: "Lock the mic open so you can speak without holding a key."),
            rows: [
                Row(invocation: String(localized: "double-tap your trigger key"),
                    effect: String(localized: "Locks the mic open for one session; tap again or press Esc to stop."),
                    settingsPath: String(localized: "Settings › Dictation › Activation › “Activation style” → “Hands-free (tap to lock)” (or just double-tap)")),
                Row(invocation: String(localized: "press Esc while locked"),
                    effect: String(localized: "Stops and discards the locked session."),
                    settingsPath: nil),
            ]
        ),
        Group(
            title: String(localized: "Spoken formatting"),
            subtitle: String(localized: "Turn spoken structure into clean text, on-device, no LLM. Each group is off by default."),
            rows: [
                Row(invocation: String(localized: "say “five dollars” / “ten cents”"),
                    effect: String(localized: "→ $5 / 10¢"),
                    settingsPath: String(localized: "Settings › Cleanup › Formatting › Currency")),
                Row(invocation: String(localized: "say “twenty twenty six”"),
                    effect: String(localized: "→ 2026 (spoken times like “ten thirty” are left alone)."),
                    settingsPath: String(localized: "Settings › Cleanup › Formatting › Numbers and years")),
                Row(invocation: String(localized: "say “bullet buy milk” / “number one …”"),
                    effect: String(localized: "→ - buy milk / 1. …"),
                    settingsPath: String(localized: "Settings › Cleanup › Formatting › Spoken lists")),
                Row(invocation: String(localized: "say “heading intro” / “bold ship it”"),
                    effect: String(localized: "→ # intro / **ship it**"),
                    settingsPath: String(localized: "Settings › Cleanup › Formatting › Markdown commands")),
            ]
        ),
        Group(
            title: String(localized: "File @-mentions (Cursor & Windsurf)"),
            subtitle: String(localized: "Say a filename and OpenWhisp writes an @-mention so your editor's autocomplete pops up."),
            rows: [
                Row(invocation: String(localized: "say “main dot t s”"),
                    effect: String(localized: "→ @main.ts (only while Cursor/Windsurf is frontmost)."),
                    settingsPath: String(localized: "Settings › Cleanup › Formatting › “Enable file tagging in code editors”")),
                Row(invocation: String(localized: "say “at main”"),
                    effect: String(localized: "→ @main (a bare mention)."),
                    settingsPath: nil),
            ]
        ),
        Group(
            title: String(localized: "AI cleanup"),
            subtitle: String(localized: "Choose how much the AI reshapes your words; your raw transcript is always kept."),
            rows: [
                Row(invocation: String(localized: "pick a cleanup level"),
                    effect: String(localized: "None (verbatim), Low, Medium, or High polish."),
                    settingsPath: String(localized: "Settings › Cleanup › Automatic Cleanup")),
                Row(invocation: String(localized: "click Revert (↺)"),
                    effect: String(localized: "Restores your exact raw words — in the post-dictation overlay or in History."),
                    settingsPath: String(localized: "Settings › Privacy & Permissions › History")),
                Row(invocation: String(localized: "use a coding-agent CLI as the engine"),
                    effect: String(localized: "Reuse claude / codex to clean up each dictation with your own subscription."),
                    settingsPath: String(localized: "Settings › Cleanup › AI Model → “Agent CLI (Claude / Codex)”")),
            ]
        ),
        Group(
            title: String(localized: "Output targets"),
            subtitle: String(localized: "Route the final transcript somewhere other than the focused app. Fails open — your words are never dropped."),
            rows: [
                Row(invocation: String(localized: "send to a file"),
                    effect: String(localized: "Append each dictation to a Markdown/text file (e.g. your daily note)."),
                    settingsPath: String(localized: "Settings › Output › Output target › File")),
                Row(invocation: String(localized: "send to a Shortcut"),
                    effect: String(localized: "Run any macOS Shortcut with your transcript as input."),
                    settingsPath: String(localized: "Settings › Output › Output target › Shortcut")),
                Row(invocation: String(localized: "send to a webhook"),
                    effect: String(localized: "POST { text, language, app, timestamp } as JSON to a URL."),
                    settingsPath: String(localized: "Settings › Output › Output target › Webhook")),
            ]
        ),
        Group(
            title: String(localized: "Launcher & automation"),
            subtitle: String(localized: "Drive OpenWhisp from Raycast, Alfred, Shortcuts, or a script."),
            rows: [
                Row(invocation: String(localized: "open \"openwhisp://record\""),
                    effect: String(localized: "Start/stop dictation from any launcher."),
                    settingsPath: nil),
                Row(invocation: String(localized: "open \"openwhisp://refine?instruction=make%20it%20formal\""),
                    effect: String(localized: "Rewrite your last result onto the clipboard."),
                    settingsPath: nil),
                Row(invocation: String(localized: "open \"openwhisp://paste-last-result\""),
                    effect: String(localized: "Paste the last result. Ready-made recipes ship in integrations/."),
                    settingsPath: nil),
            ]
        ),
        Group(
            title: String(localized: "Self-learning dictionary"),
            subtitle: String(localized: "Star, sort by use, and accept the corrections OpenWhisp proposes — all on your Mac."),
            rows: [
                Row(invocation: String(localized: "type over a misheard word"),
                    effect: String(localized: "OpenWhisp offers that fix as a suggested correction to accept."),
                    settingsPath: String(localized: "Settings › Cleanup › Vocabulary")),
                Row(invocation: String(localized: "star a rule / Sort by use"),
                    effect: String(localized: "Keeps your most-used substitutions at the top."),
                    settingsPath: nil),
            ]
        ),
    ]

    // MARK: - Onboarding "What's next" card

    /// One "next thing to explore" pointer shown at the end of onboarding — a title,
    /// a one-line pitch, and the real Settings path to reach it.
    struct NextStep: Equatable {
        let title: String
        let pitch: String
        let settingsPath: String
    }

    /// 2–3 features to point a brand-new user at once setup is done. Kept short and
    /// high-value; all live and reachable at the paths given.
    static let whatsNext: [NextStep] = [
        NextStep(
            title: String(localized: "Voice editing"),
            pitch: String(localized: "Say “scratch that” or “delete last sentence” to fix a phrase without re-dictating."),
            settingsPath: String(localized: "Settings › Output › Delivery → “Preview, then insert”")
        ),
        NextStep(
            title: String(localized: "Hands-free mode"),
            pitch: String(localized: "Double-tap your trigger key to lock the mic open — speak with your hands free."),
            settingsPath: String(localized: "Settings › Dictation › Activation")
        ),
        NextStep(
            title: String(localized: "Tune the AI cleanup"),
            pitch: String(localized: "Dial how much the AI polishes your words, from verbatim to a full rewrite."),
            settingsPath: String(localized: "Settings › Cleanup › Automatic Cleanup")
        ),
    ]

    // MARK: - Rotating overlay hints

    /// The short, dismissible hints rotated in the dictation overlay for a new
    /// user's first sessions. One line each, describing a real, discoverable
    /// feature. Order is the rotation order (see `HintRotation`). Each has a stable
    /// `id` so a dismissed hint stays dismissed across sessions.
    struct Hint: Equatable {
        /// Stable identifier, persisted in the dismissed set.
        let id: String
        /// The one-line tip text shown in the overlay.
        let text: String
    }

    /// The rotating hint deck. Deliberately small and concrete — each points at a
    /// feature a new user is unlikely to find on their own.
    static let hints: [Hint] = [
        Hint(id: "scratch-that",
             text: String(localized: "Tip: say “scratch that” to drop the last thing you said (Preview mode).")),
        Hint(id: "hands-free",
             text: String(localized: "Tip: double-tap your trigger key to lock the mic open — hands-free.")),
        Hint(id: "cleanup-dial",
             text: String(localized: "Tip: dial the AI cleanup from verbatim to a full polish in Settings › Cleanup.")),
        Hint(id: "revert",
             text: String(localized: "Tip: after a dictation, one tap reverts to your exact raw words.")),
        Hint(id: "formatting",
             text: String(localized: "Tip: turn on spoken formatting to say “bullet …” or “bold that” (Settings › Cleanup › Formatting).")),
        Hint(id: "output-targets",
             text: String(localized: "Tip: route a dictation to a file, Shortcut, or webhook (Settings › Output).")),
    ]
}
