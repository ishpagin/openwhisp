import Foundation

/// Greedy CTC decoding for GigaAM v3: argmax per frame, collapse repeats, drop
/// blank and `<unk>`, `▁` starts a word. The flat vocabulary is enough, no
/// sentencepiece at run time.
public enum GigaAMDecoding {
    public static let blank = 256
    public static let unknown = 0

    /// Argmax token per frame over a row-major [frames x classes] logits matrix.
    public static func argmax(logits: [Float], frames: Int, classes: Int) -> [Int] {
        (0..<min(frames, logits.count / max(classes, 1))).map { t in
            let row = logits[(t * classes)..<((t + 1) * classes)]
            var best = row.startIndex
            for i in row.indices where row[i] > row[best] { best = i }
            return best - row.startIndex
        }
    }

    public static func text(tokens: [Int], vocabulary: [String]) -> String {
        var out = ""
        var previous: Int?
        for token in tokens {
            defer { previous = token }
            guard token != previous, token != blank, token != unknown, token < vocabulary.count else { continue }
            out += vocabulary[token].replacingOccurrences(of: "\u{2581}", with: " ")
        }
        return out.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }

    /// One piece per line, line number = token id.
    public static func parseVocabulary(_ contents: String) -> [String] {
        var lines = contents.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }
}

/// Splits audio longer than the model's 25 s window into chunks, cutting at the
/// quietest spot shortly before each limit so a cut rarely lands mid-word. No
/// overlap, so the chunk texts simply join.
public enum GigaAMChunkPlanner {
    public static func plan(
        samples: [Float],
        maxLength: Int = GigaAMFeatures.windowSamples,
        searchSpan: Int = 3 * GigaAMFeatures.sampleRate,
        frame: Int = GigaAMFeatures.fftSize
    ) -> [Range<Int>] {
        guard maxLength > 0 else { return [] }
        var chunks: [Range<Int>] = []
        var start = 0
        while samples.count - start > maxLength {
            let limit = start + maxLength
            let searchStart = max(start + frame, limit - searchSpan)
            var cut = limit
            var quietest = Float.greatestFiniteMagnitude
            var position = limit - frame
            while position >= searchStart {
                var energy: Float = 0
                for i in position..<(position + frame) { energy += samples[i] * samples[i] }
                if energy < quietest {
                    quietest = energy
                    cut = position + frame / 2
                }
                position -= frame / 2
            }
            chunks.append(start..<cut)
            start = cut
        }
        if start < samples.count { chunks.append(start..<samples.count) }
        return chunks
    }
}
