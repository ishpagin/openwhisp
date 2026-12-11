import Foundation
import CoreML
import AVFoundation

/// GigaAM v3 inference over 16 kHz mono samples: chunk to the model's 25 s
/// window, log-mel, CoreML, greedy CTC. Not thread-safe; callers serialize.
struct GigaAMRecognizer {
    let model: MLModel
    let extractor: GigaAMFeatures.Extractor
    let vocabulary: [String]

    struct RecognizerError: LocalizedError {
        let errorDescription: String?
    }

    init(directory: URL = GigaAMFiles.directory) throws {
        guard GigaAMFiles.installed(at: directory) else {
            throw RecognizerError(errorDescription: "GigaAM model isn't downloaded - download it in Settings → Models")
        }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        model = try MLModel(contentsOf: directory.appendingPathComponent(GigaAMFiles.compiledName), configuration: config)
        extractor = try GigaAMFeatures.Extractor(
            window: GigaAMFeatures.loadTable(directory.appendingPathComponent(GigaAMFiles.windowFile)),
            filterbank: GigaAMFeatures.loadTable(directory.appendingPathComponent(GigaAMFiles.filterbankFile)))
        vocabulary = GigaAMDecoding.parseVocabulary(
            try String(contentsOf: directory.appendingPathComponent(GigaAMFiles.vocabularyFile), encoding: .utf8))
    }

    func transcribe(samples: [Float]) throws -> String {
        try GigaAMChunkPlanner.plan(samples: samples)
            .map { try transcribeWindow(samples[$0]) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private func transcribeWindow(_ samples: ArraySlice<Float>) throws -> String {
        let frames = GigaAMFeatures.frameCount(samples: samples.count)
        guard frames > 0 else { return "" }
        let mel = extractor.logMel(samples)
        let features = try MLMultiArray(
            shape: [1, NSNumber(value: GigaAMFeatures.melBins), NSNumber(value: GigaAMFeatures.windowFrames)],
            dataType: .float32)
        mel.withUnsafeBufferPointer { src in
            features.dataPointer.bindMemory(to: Float.self, capacity: mel.count)
                .update(from: src.baseAddress!, count: mel.count)
        }
        let lengths = try MLMultiArray(shape: [1], dataType: .int32)
        lengths[0] = NSNumber(value: Int32(frames))
        let output = try model.prediction(from: MLDictionaryFeatureProvider(
            dictionary: ["features": features, "feature_lengths": lengths]))

        // Output names are converter noise; the 3-D tensor is the logits.
        var logitsArray: MLMultiArray?
        var encodedLength: Int?
        for name in output.featureNames {
            guard let value = output.featureValue(for: name)?.multiArrayValue else { continue }
            if value.shape.count == 3 { logitsArray = value } else { encodedLength = value[0].intValue }
        }
        guard let logitsArray else { throw RecognizerError(errorDescription: "GigaAM returned no logits") }
        let outFrames = logitsArray.shape[1].intValue
        let classes = logitsArray.shape[2].intValue
        let logits = MLShapedArray<Float>(converting: logitsArray).scalars
        let tokens = GigaAMDecoding.argmax(
            logits: logits, frames: min(encodedLength ?? outFrames, outFrames), classes: classes)
        return GigaAMDecoding.text(tokens: tokens, vocabulary: vocabulary)
    }

    /// Any audio file AVFoundation reads, as 16 kHz mono float.
    static func loadSamples(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let target = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: Double(GigaAMFeatures.sampleRate), channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: file.processingFormat, to: target),
              let input = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw RecognizerError(errorDescription: "can't convert \(url.lastPathComponent) to 16 kHz") }
        try file.read(into: input)
        let capacity = AVAudioFrameCount(Double(input.frameLength) * target.sampleRate / file.processingFormat.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
            throw RecognizerError(errorDescription: "can't allocate audio buffer")
        }
        var fed = false
        var conversionError: NSError?
        converter.convert(to: out, error: &conversionError) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return input
        }
        if let conversionError { throw conversionError }
        guard let channel = out.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
    }
}
