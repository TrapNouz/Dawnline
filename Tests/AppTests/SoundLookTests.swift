import AVFoundation
import DawnlineCore
import Foundation
import SoundAnalysis
import Testing

/// Only to look at: whether iOS still hears water and a vacuum cleaner while music plays beside the microphone.
@Suite(.serialized) struct SoundLookTests {
    private final class Ear: NSObject, SNResultsObserving, @unchecked Sendable {
        var windows: [[String: Double]] = []
        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            windows.append(Dictionary(result.classifications.map { ($0.identifier, $0.confidence) }) { first, _ in first })
        }
    }

    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    /// With the settings of the app.
    private func listen(to sound: [Float]) throws -> [[String: Double]] {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".caf")
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count))!
        buffer.frameLength = buffer.frameCapacity
        for (index, value) in sound.enumerated() { buffer.floatChannelData![0][index] = min(1, max(-1, value)) }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
        }
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
        request.overlapFactor = 0.5
        let analyzer = try SNAudioFileAnalyzer(url: url), ear = Ear()
        try analyzer.add(request, withObserver: ear)
        analyzer.analyze()
        try? FileManager.default.removeItem(at: url)
        return ear.windows
    }

    /// One channel at 44.1 kHz. `from` in seconds.
    private func read(_ url: URL, from: Double = 0, seconds: Double) throws -> [Float] {
        let file = try AVAudioFile(forReading: url), old = file.processingFormat
        file.framePosition = min(AVAudioFramePosition(from * old.sampleRate), max(0, file.length - AVAudioFramePosition(seconds * old.sampleRate)))
        let input = AVAudioPCMBuffer(pcmFormat: old, frameCapacity: AVAudioFrameCount(seconds * old.sampleRate))!
        try file.read(into: input)
        let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 44_100) + 1000)!
        let converter = AVAudioConverter(from: old, to: format)!
        nonisolated(unsafe) var isGiven = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if isGiven { status.pointee = .endOfStream; return nil }
            isGiven = true
            status.pointee = .haveData
            return input
        }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }

    private func loudness(_ sound: [Float]) -> Float { max(0.000_01, (sound.reduce(0) { $0 + $1 * $1 } / Float(max(1, sound.count))).squareRoot()) }

    private func fetch(_ address: String) async -> URL? {
        for _ in 0..<3 {
            guard let (file, answer) = try? await URLSession.shared.download(from: URL(string: address)!), (answer as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let kept = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + "." + (address.split(separator: ".").last.map(String.init) ?? "mp3"))
            try? FileManager.default.moveItem(at: file, to: kept)
            return kept
        }
        return nil
    }

    private func line(_ name: String, _ sign: SoundSign, _ windows: [[String: Double]]) -> String {
        let best: [Double] = windows.map { window in window.filter { sign.isHeard(in: [$0.key: 1]) }.values.max() ?? 0 }
        let music = windows.map { $0["music"] ?? 0 }
        return "LOOK \(name): heard \(windows.filter { sign.isHeard(in: $0) }.count)/\(windows.count), sure \(best.map { String(Int($0 * 100)) }.joined(separator: " ")), music \(music.map { String(Int($0 * 100)) }.joined(separator: " "))"
    }

    @Test func withMusic() async throws {
        let base = "https://raw.githubusercontent.com/karolpiczak/ESC-50/master/"
        guard let (table, _) = try? await URLSession.shared.data(from: URL(string: base + "meta/esc50.csv")!) else { print("LOOK no recordings"); return }
        let rows = String(decoding: table, as: UTF8.self).split(separator: "\n").dropFirst().map { $0.split(separator: ",").map(String.init) }
        var songs: [(String, [Float])] = []
        for number in [1, 3, 8, 12] {
            guard let file = await fetch("https://www.soundhelix.com/examples/mp3/SoundHelix-Song-\(number).mp3") else { print("LOOK song \(number) not there"); continue }
            for from in [70.0, 150] {
                guard let song = try? read(file, from: from, seconds: 5) else { print("LOOK song \(number) could not be read"); continue }
                songs.append(("song \(number) at \(Int(from))", song))
            }
        }
        print("LOOK songs: \(songs.count)")
        for (name, song) in songs {
            print(line("\(name) alone, water", .water, try listen(to: song)))
            print(line("\(name) alone, vacuum", .vacuum, try listen(to: song)))
        }
        for (kind, sign, count) in [("rain", SoundSign.water, 6), ("pouring_water", .water, 5), ("vacuum_cleaner", .vacuum, 6)] {
            for (place, row) in rows.filter({ $0.count > 3 && $0[3] == kind }).prefix(count).enumerated() {
                guard let file = await fetch(base + "audio/" + row[0]), let sound = try? read(file, seconds: 5) else { print("LOOK \(row[0]) not there"); continue }
                print(line("\(kind) \(place) alone", sign, try listen(to: sound)))
                // How much louder the music is, in decibels.
                for louder in [-10, 0, 6, 12] {
                    var heard = 0, all = 0, sure: [Double] = []
                    for (_, song) in songs {
                        let gain = loudness(sound) / loudness(song) * pow(10, Float(louder) / 20)
                        let both = zip(sound, song).map { $0 + $1 * gain }, peak = both.map(abs).max() ?? 1
                        // As the iPhone does it: never louder than it can take.
                        let windows = try listen(to: both.map { $0 * min(1, 0.9 / max(0.000_1, peak)) })
                        heard += windows.filter { sign.isHeard(in: $0) }.count
                        all += windows.count
                        sure += windows.map { window in window.filter { sign.isHeard(in: [$0.key: 1]) }.values.max() ?? 0 }
                    }
                    let sorted = sure.sorted()
                    guard !sorted.isEmpty else { continue }
                    print("LOOK \(kind) \(place), music \(louder) dB: heard \(heard)/\(all), sure from \(Int(sorted[0] * 100)) over \(Int(sorted[sorted.count / 2] * 100)) to \(Int(sorted[sorted.count - 1] * 100))")
                }
            }
        }
    }
}
