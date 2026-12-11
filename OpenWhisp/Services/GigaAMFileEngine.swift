import Foundation

/// `FileTranscriptionEngine` over GigaAM v3. Batch only, so it serves both
/// hotkey dictation (record, then transcribe on stop) and every file path.
/// Ignores the whisper-specific params and the bias prompt: GigaAM has no bias
/// input (vocabulary goes through substitutions, see EngineCapabilities).
final class GigaAMFileEngine: FileTranscriptionEngine {
    var onTranscriptionComplete: ((UUID, String) -> Void)?
    var onTranscriptionError: ((UUID, String) -> Void)?
    var onProgress: ((Int) -> Void)?
    var onWorkerStatus: ((String) -> Void)?

    private let queue = DispatchQueue(label: "openwhisp.gigaam", qos: .userInitiated)
    // Touched only on `queue`.
    private var recognizer: GigaAMRecognizer?

    func warmServer(binaryPath: String, modelPath: String) {
        queue.async { [weak self] in
            guard let self, GigaAMFiles.installed() else { return }
            _ = try? self.loadedRecognizer()
        }
    }

    func stopServer() {
        queue.async { [weak self] in self?.recognizer = nil }
    }

    func transcribe(
        requestID: UUID,
        binaryPath: String,
        modelPath: String,
        language: String,
        wavPath: String,
        deleteWhenDone: Bool,
        backend: WhisperBackend,
        prompt: String
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            defer { if deleteWhenDone { try? FileManager.default.removeItem(atPath: wavPath) } }
            do {
                let recognizer = try self.loadedRecognizer()
                let samples = try GigaAMRecognizer.loadSamples(URL(fileURLWithPath: wavPath))
                let text = try Instrumentation.measure("gigaam.transcribe") {
                    try recognizer.transcribe(samples: samples)
                }
                DispatchQueue.main.async { self.onTranscriptionComplete?(requestID, text) }
            } catch {
                NSLog("[GigaAM] transcription failed: %@", error.localizedDescription)
                DispatchQueue.main.async {
                    self.onTranscriptionError?(requestID, "GigaAM failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func loadedRecognizer() throws -> GigaAMRecognizer {
        if let recognizer { return recognizer }
        report("Preparing GigaAM model…")
        do {
            let loaded = try GigaAMRecognizer()
            recognizer = loaded
            report("GigaAM ready")
            return loaded
        } catch {
            report("GigaAM model unavailable")
            throw error
        }
    }

    private func report(_ status: String) {
        DispatchQueue.main.async { [weak self] in self?.onWorkerStatus?(status) }
    }
}
