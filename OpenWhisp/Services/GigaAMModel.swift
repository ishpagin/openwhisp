import Foundation
import CoreML
import CryptoKit
import Combine

/// Download, verification and install of the GigaAM v3 CoreML model
/// (huggingface.co/inhum/gigaam-v3-coreml), plus the observable state the Models
/// pane shows. Files are fetched into a staging folder, checked against pinned
/// SHA-256s, the package is compiled once, and only then is the staging folder
/// renamed into place, so "the folder exists" means "complete".
@MainActor
final class GigaAMModel: ObservableObject {
    static let shared = GigaAMModel()

    @Published private(set) var isDownloading = false
    @Published private(set) var progress: Double?
    @Published private(set) var status = ""
    @Published private(set) var failed = false
    @Published private(set) var isInstalled = GigaAMFiles.installed()

    /// Single-flight download, then `then` on success. No-op when installed.
    func ensureInstalled(then: (() -> Void)? = nil) {
        isInstalled = GigaAMFiles.installed()
        guard !isInstalled else { then?(); return }
        guard !isDownloading else { return }
        isDownloading = true
        failed = false
        progress = nil
        status = String(localized: "Downloading \(GigaAMFiles.label)…")
        Task {
            do {
                try await GigaAMFiles.install { fraction in
                    Task { @MainActor in
                        guard self.isDownloading else { return }
                        self.progress = fraction
                        self.status = String(localized: "Downloading \(GigaAMFiles.label)… \(Int(fraction * 100))%")
                    }
                }
                self.status = String(localized: "\(GigaAMFiles.label) installed")
                self.isInstalled = true
                then?()
            } catch {
                NSLog("[GigaAM] install failed: %@", error.localizedDescription)
                self.status = String(localized: "Download failed: \(error.localizedDescription)")
                self.failed = true
            }
            self.isDownloading = false
            self.progress = nil
        }
    }

    func refresh() { isInstalled = GigaAMFiles.installed() }
}

/// The pinned model files and the install steps, usable off the main actor
/// (the app and scripts/gigaam-transcribe.sh share them).
enum GigaAMFiles {
    struct File {
        let path: String
        let sha256: String
        let bytes: Int64
    }

    // Pinned to a commit so the hashes below can't drift under us.
    static let revision = "43dc96918bc232deafa7b7d0600fb499806f7ac1"
    static let baseURL = URL(string: "https://huggingface.co/inhum/gigaam-v3-coreml/resolve/\(revision)/")!
    static let packageName = "gigaam_v3_e2e.mlpackage"
    static let compiledName = "gigaam_v3_e2e.mlmodelc"
    static let windowFile = "gigaam-window.f32"
    static let filterbankFile = "gigaam-melfb.f32"
    static let vocabularyFile = "gigaam-vocab.txt"
    static let label = "GigaAM v3 (Russian)"

    static let files: [File] = [
        File(path: "\(packageName)/Manifest.json",
             sha256: "cd7840db2ffe56befcbb3e324dc661846ac5706c4a8c3725be56ff67b37e2eb2", bytes: 617),
        File(path: "\(packageName)/Data/com.apple.CoreML/model.mlmodel",
             sha256: "8e0c43329503b3b2fc41f6e594f44d7b35acdd0bd61a91bf5741557d716be957", bytes: 469_254),
        File(path: "\(packageName)/Data/com.apple.CoreML/weights/weight.bin",
             sha256: "706153a1e14e2b26f328f394f3eded2689865eaf2d653c021006a4f3ab3a0ec6", bytes: 441_914_178),
        File(path: filterbankFile,
             sha256: "e87260b36046d4384ea4e7ca82ff7e5a82b4f85381c34b16ccfa79c0803ffba2", bytes: 41_216),
        File(path: windowFile,
             sha256: "834a6744851a775dbb1831e9e17f0f702599b4d52c1d97d7638b3f170824419f", bytes: 1_280),
        File(path: vocabularyFile,
             sha256: "a5aac1a2913150f1e5400cfca1765406c01d0792c5842e3a1deea85bc8dfbc09", bytes: 1_083),
    ]

    static var directory: URL {
        WhisperModelPaths.applicationSupportModelsDirectory()
            .deletingLastPathComponent()
            .appendingPathComponent("gigaam-v3", isDirectory: true)
    }

    static func installed(at dir: URL = directory) -> Bool {
        let fm = FileManager.default
        return ["\(compiledName)/coremldata.bin", windowFile, filterbankFile, vocabularyFile]
            .allSatisfy { fm.fileExists(atPath: dir.appendingPathComponent($0).path) }
    }

    struct InstallError: LocalizedError {
        let errorDescription: String?
    }

    static func storageItems(active: Bool) -> [ModelStorage.Item] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return [ModelStorage.Item(
            kind: .gigaam, label: label, path: directory.path,
            bytes: ModelStorage.directorySize(at: directory), isActive: active)]
    }

    /// Fetch, verify, compile and move into `dir`. Throws on any mismatch and
    /// leaves the previous install (if any) untouched.
    static func install(
        into dir: URL = directory,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fm = FileManager.default
        let staging = dir.deletingLastPathComponent().appendingPathComponent(".\(dir.lastPathComponent).staging")
        try? fm.removeItem(at: staging)
        try staging.createDirectories()
        defer { try? fm.removeItem(at: staging) }

        let total = files.reduce(Int64(0)) { $0 + $1.bytes }
        var done: Int64 = 0
        for file in files {
            let base = done
            let tmp = try await ModelDownloader.download(from: baseURL.appendingPathComponent(file.path)) { written, _ in
                progress(Double(base + written) / Double(total))
            }
            defer { try? fm.removeItem(at: tmp) }
            let hash = try sha256(of: tmp)
            guard hash == file.sha256 else {
                throw InstallError(errorDescription: "\(file.path) failed its checksum")
            }
            let target = staging.appendingPathComponent(file.path)
            try target.deletingLastPathComponent().createDirectories()
            try fm.moveItem(at: tmp, to: target)
            done += file.bytes
        }

        let package = staging.appendingPathComponent(packageName)
        let compiled = try await MLModel.compileModel(at: package)
        try fm.moveItem(at: compiled, to: staging.appendingPathComponent(compiledName))
        // The compiled bundle carries its own copy of the weights.
        try fm.removeItem(at: package)
        guard installed(at: staging) else {
            throw InstallError(errorDescription: "compiled model is incomplete")
        }
        try? fm.removeItem(at: dir)
        try fm.moveItem(at: staging, to: dir)
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
