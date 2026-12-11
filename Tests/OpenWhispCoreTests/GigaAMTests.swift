import XCTest
@testable import OpenWhispCore

final class GigaAMTests: XCTestCase {

    // MARK: - Engine wiring

    func testGigaAMTranscribesTheWholeRecordingEvenInLiveModes() {
        XCTAssertFalse(StreamingRoutePolicy.usesLiveChunks(engine: "gigaam", liveMode: true))
        XCTAssertTrue(StreamingRoutePolicy.usesLiveChunks(engine: "whisper", liveMode: true))
        XCTAssertFalse(StreamingRoutePolicy.usesLiveChunks(engine: "whisper", liveMode: false))
    }

    func testGigaAMIsBatchRussianOnlyWithoutBiasTerms() {
        XCTAssertFalse(StreamingRoutePolicy.usesStreamingSession(engine: "gigaam", liveMode: false))
        XCTAssertFalse(StreamingRoutePolicy.usesStreamingSession(engine: "gigaam", liveMode: true))
        XCTAssertEqual(FileEngineChoice.choice(for: "gigaam"), .gigaam)
        XCTAssertFalse(EngineCapabilities.supportsVocabularyBiasing(transcriptionEngine: "gigaam"))
        XCTAssertEqual(EngineCapabilities.streamingPrompt(transcriptionEngine: "gigaam", vocabularyPrompt: "Kubernetes"), "")
        XCTAssertTrue(EngineCapabilities.allowsLanguagePick(languageCode: "auto", transcriptionEngine: "gigaam"))
        XCTAssertTrue(EngineCapabilities.allowsLanguagePick(languageCode: "ru", transcriptionEngine: "gigaam"))
        XCTAssertFalse(EngineCapabilities.allowsLanguagePick(languageCode: "en", transcriptionEngine: "gigaam"))
        XCTAssertFalse(EngineCapabilities.allowsLanguagePick(languageCode: "de", transcriptionEngine: "gigaam"))
    }

    // GigaAM has no bias input, so Cyrillic substitutions are its only vocabulary.
    func testSubstitutionsWorkOnCyrillicOutput() {
        let rule = Vocabulary.Substitution(from: "кубернетес", to: "Kubernetes")
        let substitutor = VocabularySubstitutor(substitutions: [rule])
        XCTAssertEqual(substitutor.apply(to: "Разверни в Кубернетес сегодня."), "Разверни в Kubernetes сегодня.")
        XCTAssertEqual(substitutor.apply(to: "кубернетеса"), "кубернетеса")
    }

    // MARK: - CTC decoding

    private let vocab: [String] = {
        var v = (0..<256).map { "p\($0)" }
        v[0] = "<unk>"
        v[1] = "\u{2581}"
        v[2] = "\u{2581}при"
        v[3] = "вет"
        v[4] = "\u{2581}мир"
        v[5] = "."
        return v
    }()

    func testCollapsesRepeatsDropsBlankAndUnknown() {
        let b = GigaAMDecoding.blank
        let tokens = [b, 2, 2, b, 3, 3, 0, b, 4, b, 4, 5, b]
        XCTAssertEqual(GigaAMDecoding.text(tokens: tokens, vocabulary: vocab), "привет мир мир.")
    }

    func testBareBoundaryPieceAndEmptyInput() {
        XCTAssertEqual(GigaAMDecoding.text(tokens: [1, 3, 1, 5], vocabulary: vocab), "вет .")
        XCTAssertEqual(GigaAMDecoding.text(tokens: [], vocabulary: vocab), "")
        XCTAssertEqual(GigaAMDecoding.text(tokens: [GigaAMDecoding.blank, 999], vocabulary: vocab), "")
    }

    func testArgmaxPerFrame() {
        let logits: [Float] = [0, 5, 1,   9, 0, 0,   0, 0, 2]
        XCTAssertEqual(GigaAMDecoding.argmax(logits: logits, frames: 3, classes: 3), [1, 0, 2])
        XCTAssertEqual(GigaAMDecoding.argmax(logits: logits, frames: 2, classes: 3), [1, 0])
    }

    func testVocabularyLineNumberIsTokenID() {
        XCTAssertEqual(GigaAMDecoding.parseVocabulary("<unk>\n\u{2581}\n.\n"), ["<unk>", "\u{2581}", "."])
    }

    // MARK: - Chunk planner

    func testShortAudioIsOneChunk() {
        XCTAssertEqual(GigaAMChunkPlanner.plan(samples: [Float](repeating: 1, count: 100), maxLength: 100), [0..<100])
        XCTAssertEqual(GigaAMChunkPlanner.plan(samples: [], maxLength: 100), [])
    }

    func testCutsAtTheQuietGapBeforeTheLimit() {
        var samples = [Float](repeating: 1, count: 250)
        for i in 80..<90 { samples[i] = 0 }
        let chunks = GigaAMChunkPlanner.plan(samples: samples, maxLength: 100, searchSpan: 40, frame: 8)
        XCTAssertEqual(chunks.first?.lowerBound, 0)
        XCTAssertTrue((80..<90).contains(chunks[0].upperBound), "cut \(chunks[0].upperBound) misses the gap")
        assertCovers(chunks, count: 250, maxLength: 100)
    }

    func testLoudAudioStillSplitsWithinLimit() {
        let samples = (0..<1000).map { Float(($0 % 7) + 1) }
        let chunks = GigaAMChunkPlanner.plan(samples: samples, maxLength: 100, searchSpan: 30, frame: 8)
        XCTAssertGreaterThanOrEqual(chunks.count, 10)
        assertCovers(chunks, count: 1000, maxLength: 100)
    }

    private func assertCovers(_ chunks: [Range<Int>], count: Int, maxLength: Int, file: StaticString = #filePath, line: UInt = #line) {
        var expected = 0
        for chunk in chunks {
            XCTAssertEqual(chunk.lowerBound, expected, file: file, line: line)
            XCTAssertLessThanOrEqual(chunk.count, maxLength, file: file, line: line)
            XCTAssertFalse(chunk.isEmpty, file: file, line: line)
            expected = chunk.upperBound
        }
        XCTAssertEqual(expected, count, file: file, line: line)
    }

    // MARK: - Mel frontend

    func testWindowAndFrameMath() {
        XCTAssertEqual(GigaAMFeatures.windowSamples, 400_000)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: GigaAMFeatures.windowSamples), GigaAMFeatures.windowFrames)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: 319), 0)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: 320), 1)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: 479), 1)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: 480), 2)
        XCTAssertEqual(GigaAMFeatures.frameCount(samples: 16_000), 99)
    }

    func testPowerSpectrumMatchesNaiveDFT() throws {
        let n = GigaAMFeatures.fftSize
        let window = (0..<n).map { 0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(n)) }
        let extractor = try GigaAMFeatures.Extractor(
            window: window,
            filterbank: [Float](repeating: 0, count: GigaAMFeatures.melBins * GigaAMFeatures.frequencyBins))
        let frame = (0..<n).map { sin(Float($0) * 0.37) + 0.3 * cos(Float($0) * 1.9) + 0.1 }
        let power = extractor.powerSpectrum(frame[...])
        XCTAssertEqual(power.count, GigaAMFeatures.frequencyBins)
        for k in [0, 1, 19, 80, 97, 160] {
            var re: Double = 0, im: Double = 0
            for t in 0..<n {
                let x = Double(frame[t] * window[t])
                let angle = -2 * Double.pi * Double(k * t) / Double(n)
                re += x * cos(angle)
                im += x * sin(angle)
            }
            let want = re * re + im * im
            XCTAssertEqual(Double(power[k]), want, accuracy: max(1e-3, want * 1e-3), "bin \(k)")
        }
    }

    func testLogMelShapeAndClamp() throws {
        // Filterbank in the shipped frequency-major layout: mel m takes bin m only.
        var filterbank = [Float](repeating: 0, count: GigaAMFeatures.frequencyBins * GigaAMFeatures.melBins)
        for m in 0..<GigaAMFeatures.melBins { filterbank[m * GigaAMFeatures.melBins + m] = 1 }
        let extractor = try GigaAMFeatures.Extractor(
            window: [Float](repeating: 1, count: GigaAMFeatures.fftSize), filterbank: filterbank)
        let mel = extractor.logMel([Float](repeating: 0.5, count: 16_000)[...])
        XCTAssertEqual(mel.count, GigaAMFeatures.melBins * GigaAMFeatures.windowFrames)
        // DC of a constant 0.5 over 320 samples: (160)^2.
        XCTAssertEqual(mel[0], log(160 * 160), accuracy: 1e-3)
        // Padding frames are silence: clamped to log(1e-9).
        XCTAssertEqual(mel[GigaAMFeatures.windowFrames - 1], log(1e-9), accuracy: 1e-3)
        // Non-DC bins of a constant signal are ~0, clamped.
        XCTAssertEqual(mel[5 * GigaAMFeatures.windowFrames], log(1e-9), accuracy: 1)
    }

    func testRejectsWrongTables() {
        XCTAssertThrowsError(try GigaAMFeatures.Extractor(window: [1, 2], filterbank: []))
    }
}
