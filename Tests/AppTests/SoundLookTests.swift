import AVFoundation
import Foundation
import SoundAnalysis
import Testing

/// Only to look at: which sounds iOS knows by name, and how well it hears some of them.
@Suite struct SoundLookTests {
    private final class Ear: NSObject, SNResultsObserving, @unchecked Sendable {
        var heard: [String: [Double]] = [:]
        var windows = 0

        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            windows += 1
            for one in result.classifications where one.confidence > 0.1 { heard[one.identifier, default: []].append(one.confidence) }
        }

        /// The names it heard, with the part of the time and how sure it was.
        var summary: String {
            heard.map { (name: $0.key, part: Double($0.value.count) / Double(max(1, windows)), sure: $0.value.reduce(0, +) / Double($0.value.count)) }
                .sorted { $0.part * $0.sure > $1.part * $1.sure }.prefix(5)
                .map { "\($0.name) \(Int($0.part * 100))% of the time, \(Int($0.sure * 100))% sure" }.joined(separator: "; ")
        }
    }

    private func listen(to file: URL) throws -> String {
        let analyzer = try SNAudioFileAnalyzer(url: file), ear = Ear()
        try analyzer.add(SNClassifySoundRequest(classifierIdentifier: .version1), withObserver: ear)
        analyzer.analyze()
        return ear.summary
    }

    @Test func names() throws {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        print("LOOK names:", request.knownClassifications.sorted().joined(separator: ","))
        print("LOOK window:", request.windowDuration.seconds, "overlap", request.overlapFactor)
    }

    /// Noise like that of a shower, and silence with a little hiss.
    @Test func noise() throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        for (name, loud, bright) in [("shower noise", Float(0.25), Float(0.6)), ("soft shower noise", 0.05, 0.6), ("deep noise", 0.25, 0.05), ("almost silence", 0.002, 0.3)] {
            let url = FileManager.default.temporaryDirectory.appending(path: "\(name).caf")
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 10)!
            buffer.frameLength = buffer.frameCapacity
            var last = Float(0), random = SystemRandomNumberGenerator()
            for index in 0..<Int(buffer.frameLength) {
                last += (Float.random(in: -1...1, using: &random) - last) * bright
                let drop: Float = Float.random(in: 0...1, using: &random) < 0.0008 ? Float.random(in: -1...1, using: &random) * 2 : 0
                buffer.floatChannelData![0][index] = (last + drop) * loud
            }
            do {
                let file = try AVAudioFile(forWriting: url, settings: format.settings)
                try file.write(from: buffer)
            }
            print("LOOK \(name):", try listen(to: url))
        }
    }

    /// Public recordings for testing, five seconds each.
    @Test func recordings() async throws {
        let base = "https://raw.githubusercontent.com/karolpiczak/ESC-50/master/"
        guard let (table, _) = try? await URLSession.shared.data(from: URL(string: base + "meta/esc50.csv")!) else { print("LOOK no recordings"); return }
        let rows = String(decoding: table, as: UTF8.self).split(separator: "\n").dropFirst().map { $0.split(separator: ",").map(String.init) }
        for kind in ["brushing_teeth", "pouring_water", "toilet_flush", "vacuum_cleaner", "washing_machine", "keyboard_typing", "rain", "footsteps", "snoring", "clock_alarm", "can_opening", "drinking_sipping", "door_wood_creaks"] {
            for row in rows.filter({ $0.count > 3 && $0[3] == kind }).prefix(6) {
                guard let (sound, _) = try? await URLSession.shared.data(from: URL(string: base + "audio/" + row[0])!) else { continue }
                let url = FileManager.default.temporaryDirectory.appending(path: row[0])
                try sound.write(to: url)
                print("LOOK \(kind) \(row[0]):", (try? listen(to: url)) ?? "could not be read")
            }
        }
    }
}
