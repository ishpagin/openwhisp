import Foundation
import Accelerate

/// Log-mel frontend for the GigaAM v3 CoreML model. The model takes features,
/// not audio, so this has to match the checkpoint's own preprocessor exactly:
/// 16 kHz mono, n_fft = win = 320, hop 160, center = false, power 2, the shipped
/// window and mel filterbank (they match no standard recipe), log(clamp(x, 1e-9, 1e9)).
public enum GigaAMFeatures {
    public static let sampleRate = 16_000
    public static let fftSize = 320
    public static let hop = 160
    public static let melBins = 64
    public static let frequencyBins = fftSize / 2 + 1
    /// The model input is a fixed 25 s window; dynamic shapes didn't survive conversion.
    public static let windowFrames = 2499
    public static let windowSamples = (windowFrames - 1) * hop + fftSize

    public static func frameCount(samples: Int) -> Int {
        samples < fftSize ? 0 : (samples - fftSize) / hop + 1
    }

    public enum FeatureError: Error, Equatable {
        case badTable(String)
    }

    /// Frontend bound to the shipped tables. `window` is 320 floats; `filterbank`
    /// is the shipped file as is, frequency-major (161 rows of 64 mel weights),
    /// whatever the README's "64 x 161" suggests.
    public struct Extractor {
        // One read-only setup for the process: Execute on it is thread-safe.
        private static let sharedDFT = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(fftSize), .FORWARD)

        let window: [Float]
        let filterbank: [Float]
        let dft: vDSP_DFT_Setup

        public init(window: [Float], filterbank: [Float]) throws {
            guard window.count == fftSize else { throw FeatureError.badTable("window has \(window.count) values") }
            guard filterbank.count == melBins * frequencyBins else {
                throw FeatureError.badTable("filterbank has \(filterbank.count) values")
            }
            guard let dft = Self.sharedDFT else {
                throw FeatureError.badTable("no DFT setup for \(fftSize)")
            }
            self.window = window
            var melMajor = [Float](repeating: 0, count: filterbank.count)
            vDSP_mtrans(filterbank, 1, &melMajor, 1, vDSP_Length(melBins), vDSP_Length(frequencyBins))
            self.filterbank = melMajor
            self.dft = dft
        }

        /// Power spectrum of one 320-sample frame (161 bins).
        public func powerSpectrum(_ frame: ArraySlice<Float>) -> [Float] {
            var windowed = [Float](repeating: 0, count: fftSize)
            vDSP_vmul(Array(frame), 1, window, 1, &windowed, 1, vDSP_Length(fftSize))
            let half = fftSize / 2
            var inReal = [Float](repeating: 0, count: half)
            var inImag = [Float](repeating: 0, count: half)
            for i in 0..<half {
                inReal[i] = windowed[2 * i]
                inImag[i] = windowed[2 * i + 1]
            }
            var outReal = [Float](repeating: 0, count: half)
            var outImag = [Float](repeating: 0, count: half)
            vDSP_DFT_Execute(dft, inReal, inImag, &outReal, &outImag)
            // zrop returns 2x the DFT and packs the Nyquist bin into imag[0].
            var power = [Float](repeating: 0, count: frequencyBins)
            power[0] = outReal[0] * outReal[0] / 4
            power[half] = outImag[0] * outImag[0] / 4
            for k in 1..<half {
                power[k] = (outReal[k] * outReal[k] + outImag[k] * outImag[k]) / 4
            }
            return power
        }

        /// Model input for up to 25 s of audio: 64 x `windowFrames` row-major,
        /// computed over the audio zero-padded to the full window.
        public func logMel(_ samples: ArraySlice<Float>) -> [Float] {
            var padded = [Float](repeating: 0, count: windowSamples)
            let count = min(samples.count, windowSamples)
            padded.replaceSubrange(0..<count, with: samples.prefix(count))

            let frames = windowFrames
            var powerT = [Float](repeating: 0, count: frequencyBins * frames)
            for t in 0..<frames {
                let start = t * hop
                let power = powerSpectrum(padded[start..<(start + fftSize)])
                for k in 0..<frequencyBins { powerT[k * frames + t] = power[k] }
            }
            var mel = [Float](repeating: 0, count: melBins * frames)
            vDSP_mmul(filterbank, 1, powerT, 1, &mel, 1,
                      vDSP_Length(melBins), vDSP_Length(frames), vDSP_Length(frequencyBins))
            var low: Float = 1e-9
            var high: Float = 1e9
            vDSP_vclip(mel, 1, &low, &high, &mel, 1, vDSP_Length(mel.count))
            var n = Int32(mel.count)
            vvlogf(&mel, mel, &n)
            return mel
        }
    }

    /// Little-endian float32 table as shipped next to the model.
    public static func loadTable(_ url: URL) throws -> [Float] {
        let data = try Data(contentsOf: url)
        return data.withUnsafeBytes { raw in
            (0..<(data.count / 4)).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))) }
        }
    }
}
