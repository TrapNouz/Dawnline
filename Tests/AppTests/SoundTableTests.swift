import AVFoundation
import Foundation
import SoundAnalysis
import Testing

/// Only to look at: what iOS hears in 2000 everyday sounds, as raw numbers to work with. Needs SOUNDS, a folder with the recordings and songs.
@Suite(.serialized) struct SoundTableTests {
    private final class Ear: NSObject, SNResultsObserving, @unchecked Sendable {
        var windows: [String] = []
        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            windows.append(result.classifications.filter { $0.confidence >= 0.01 }.map { "\($0.identifier)=\(Int($0.confidence * 1000))" }.joined(separator: ","))
        }
    }

    private final class Table: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        func add(_ name: String, _ kind: String, _ how: String, _ windows: [String]) {
            lock.withLock { for (place, window) in windows.enumerated() { lines.append("\(name)|\(kind)|\(how)|\(place)|\(window)") } }
        }
        var text: String { lock.withLock { lines.joined(separator: "\n") } }
        var count: Int { lock.withLock { lines.count } }
    }

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private static func listen(to sound: [Float], window: Double) throws -> [String] {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".caf")
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count))!
        buffer.frameLength = buffer.frameCapacity
        for (index, value) in sound.enumerated() { buffer.floatChannelData![0][index] = min(1, max(-1, value)) }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
        }
        defer { try? FileManager.default.removeItem(at: url) }
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: window, preferredTimescale: 48_000)
        request.overlapFactor = 0.5
        let analyzer = try SNAudioFileAnalyzer(url: url), ear = Ear()
        try analyzer.add(request, withObserver: ear)
        analyzer.analyze()
        return ear.windows
    }

    private static func read(_ url: URL, from: Double = 0, seconds: Double) throws -> [Float] {
        let file = try AVAudioFile(forReading: url), old = file.processingFormat
        file.framePosition = min(AVAudioFramePosition(from * old.sampleRate), max(0, file.length - AVAudioFramePosition(seconds * old.sampleRate)))
        let input = AVAudioPCMBuffer(pcmFormat: old, frameCapacity: AVAudioFrameCount(seconds * old.sampleRate))!
        try file.read(into: input)
        let channels = Int(old.channelCount), count = Int(input.frameLength)
        // Every recording and song here has 44.1 kHz already.
        return (0..<count).map { index in (0..<channels).reduce(Float(0)) { $0 + input.floatChannelData![$1][index] } / Float(channels) }
    }

    private static func loudness(_ sound: [Float]) -> Float { max(0.000_01, (sound.reduce(0) { $0 + $1 * $1 } / Float(max(1, sound.count))).squareRoot()) }

    @Test func table() throws {
        guard let place = ProcessInfo.processInfo.environment["SOUNDS"] else { print("LOOK no folder"); return }
        let folder = URL(filePath: place), table = Table()
        let rows = try String(contentsOf: folder.appending(path: "esc50.csv"), encoding: .utf8).split(separator: "\n").dropFirst().map { $0.split(separator: ",").map(String.init) }.filter { $0.count > 3 }
        print("LOOK \(rows.count) recordings")
        var songs: [(name: String, sound: [Float])] = []
        for number in 1...16 {
            for from in [40.0, 100, 170] {
                if let sound = try? Self.read(folder.appending(path: "song\(number).mp3"), from: from, seconds: 5) { songs.append(("song\(number)at\(Int(from))", sound)) }
            }
        }
        print("LOOK \(songs.count) pieces of songs")
        nonisolated(unsafe) let pieces = songs
        DispatchQueue.concurrentPerform(iterations: pieces.count) { index in
            if let windows = try? Self.listen(to: pieces[index].sound, window: 1.5) { table.add(pieces[index].name, "song", "alone", windows) }
        }
        // Hiss as a microphone has it in a quiet room, from very soft to clear.
        for (step, level) in [Float(0.0003), 0.001, 0.003, 0.01, 0.03].enumerated() {
            for bright in [Float(0.05), 0.3, 0.9] {
                var last = Float(0)
                let hiss = (0..<44_100 * 20).map { _ -> Float in
                    last += (Float.random(in: -1...1) - last) * bright
                    return last * level
                }
                table.add("hiss\(step)b\(Int(bright * 100))", "hiss", "alone", try Self.listen(to: hiss, window: 1.5))
            }
        }
        let mixed: Set<String> = ["rain", "pouring_water", "water_drops", "vacuum_cleaner", "washing_machine", "toilet_flush"]
        let start = Date.now
        DispatchQueue.concurrentPerform(iterations: rows.count) { index in
            let row = rows[index], kind = row[3], name = row[0]
            guard let sound = try? Self.read(folder.appending(path: name), seconds: 5) else { return }
            if let windows = try? Self.listen(to: sound, window: 1.5) { table.add(name, kind, "alone", windows) }
            if let windows = try? Self.listen(to: sound, window: 3) { table.add(name, kind, "long", windows) }
            guard mixed.contains(kind) else { return }
            if let windows = try? Self.listen(to: sound.map { $0 * 0.1 }, window: 1.5) { table.add(name, kind, "far", windows) }
            for (turn, louder) in [0, 6, 12].enumerated() {
                let song = pieces[(index * 7 + turn * 5) % pieces.count].sound
                let gain = Self.loudness(sound) / Self.loudness(song) * pow(10, Float(louder) / 20)
                let both = zip(sound, song).map { $0 + $1 * gain }, peak = both.map(abs).max() ?? 1
                if let windows = try? Self.listen(to: both.map { $0 * min(1, 0.9 / max(0.000_1, peak)) }, window: 1.5) { table.add(name, kind, "music\(louder)", windows) }
            }
        }
        print("LOOK \(table.count) windows in \(Int(Date.now.timeIntervalSince(start))) s")
        try table.text.write(to: folder.appending(path: "table.txt"), atomically: true, encoding: .utf8)
    }
}
