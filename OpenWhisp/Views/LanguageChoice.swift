import SwiftUI
import AppKit

/// Russian / English radio choice plus the relaunch the switch needs: macOS
/// reads the UI language only at launch. Shared by onboarding and General.
struct LanguageChoiceView: View {
    @Binding var choice: AppLanguage
    /// The caller saves its settings here, then `AppRelaunch.relaunch()` runs.
    var onRelaunch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Language", selection: $choice) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(verbatim: language.nativeName).tag(language)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            if choice != AppRelaunch.runningLanguage {
                // Worded in the picked language: that is the one the user reads.
                Text(verbatim: AppRelaunch.text("The new language applies after OpenWhisp relaunches.", in: choice))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    AppRelaunch.setUILanguage(choice)
                    onRelaunch()
                    AppRelaunch.relaunch()
                } label: {
                    Text(verbatim: AppRelaunch.text("Relaunch", in: choice))
                }
            }
        }
    }
}

enum AppRelaunch {
    static var runningLanguage: AppLanguage {
        AppLanguage.current(localizations: Bundle.main.preferredLocalizations)
    }

    /// Per-app override of the system language list; applies from the next launch.
    static func setUILanguage(_ language: AppLanguage) {
        UserDefaults.standard.set(language.appleLanguages, forKey: "AppleLanguages")
    }

    /// A string from the given language's table, not the running one.
    static func text(_ key: String, in language: AppLanguage) -> String {
        guard let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// Starts a fresh copy once this process is gone (two copies would fight
    /// over the hotkey and the agent bridge socket), then quits.
    static func relaunch() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = [
            "-c",
            "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
            Bundle.main.bundlePath,
        ]
        do {
            try task.run()
        } catch {
            return
        }
        NSApp.terminate(nil)
    }
}
