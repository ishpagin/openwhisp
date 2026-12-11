import Foundation

// Runs the app's GigaAM engine code on audio files outside the GUI. Installs the
// model first (same download + checksum + compile as Settings) when missing.
// Built and run by scripts/gigaam-transcribe.sh.

@main
enum GigaAMHarness {
    static func log(_ message: String) {
        FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    }

    static func main() async {
        let paths = Array(CommandLine.arguments.dropFirst())
        guard !paths.isEmpty else {
            log("usage: gigaam-transcribe <audio file>...")
            exit(2)
        }
        do {
            if !GigaAMFiles.installed() {
                log("installing model into \(GigaAMFiles.directory.path)")
                let started = Date()
                let last = LastPercent()
                try await GigaAMFiles.install { fraction in
                    if last.advance(to: Int(fraction * 100)) { log("download \(Int(fraction * 100))%") }
                }
                log(String(format: "installed in %.1f s", Date().timeIntervalSince(started)))
            }
            var started = Date()
            let recognizer = try GigaAMRecognizer()
            log(String(format: "model loaded in %.2f s", Date().timeIntervalSince(started)))
            for path in paths {
                let samples = try GigaAMRecognizer.loadSamples(URL(fileURLWithPath: path))
                started = Date()
                let text = try recognizer.transcribe(samples: samples)
                let elapsed = Date().timeIntervalSince(started)
                let audio = Double(samples.count) / Double(GigaAMFeatures.sampleRate)
                print(String(format: "== %@ (%.1f s audio, %.2f s)", (path as NSString).lastPathComponent, audio, elapsed))
                print(text)
            }
        } catch {
            log("error: \(error.localizedDescription)")
            exit(1)
        }
    }
}

final class LastPercent: @unchecked Sendable {
    private var value = -1
    private let lock = NSLock()
    func advance(to percent: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard percent >= value + 5 else { return false }
        value = percent
        return true
    }
}
