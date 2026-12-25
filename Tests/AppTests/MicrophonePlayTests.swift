import AVFoundation
import DawnlineCore
import Foundation
import Testing
@testable import Dawnline

/// Only to look at: real recordings through the real microphone code and the real rules. Needs SOUNDS.
@MainActor
@Suite(.serialized) struct MicrophonePlayTests {
    @MainActor private final class Heard { var reports: [Sounds] = [] }

    @Test func wholeTasks() async throws {
        guard let place = ProcessInfo.processInfo.environment["SOUNDS"] else { print("LOOK no folder"); return }
        let folder = URL(filePath: place)
        let rows = try String(contentsOf: folder.appending(path: "esc50.csv"), encoding: .utf8).split(separator: "\n").dropFirst().map { $0.split(separator: ",").map(String.init) }.filter { $0.count > 3 }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        for (kind, symbol) in [("rain", "shower.fill"), ("pouring_water", "sink.fill"), ("brushing_teeth", "mouth.fill"), ("vacuum_cleaner", "robotic.vacuum.fill")] {
            for row in rows.filter({ $0[3] == kind }).prefix(8) {
                let file = try AVAudioFile(forReading: folder.appending(path: row[0])), input = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44_100 * 5))
                try file.read(into: input)
                let sound = Array(UnsafeBufferPointer(start: input.floatChannelData![0], count: Int(input.frameLength)))
                // Eighty seconds of the task, then a quiet room.
                var samples: [Float] = []
                for _ in 0..<16 { samples += sound }
                let end = Double(samples.count) / 44_100
                samples += (0..<44_100 * 80).map { _ in Float.random(in: -0.0015...0.0015) }
                let heard = Heard(), ear = Microphone { heard.reports.append($0) }
                try ear.prepare(for: format)
                var at = 0
                while at < samples.count {
                    let length = min(8192, samples.count - at), piece = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
                    piece.frameLength = AVAudioFrameCount(length)
                    for index in 0..<length { piece.floatChannelData?[0][index] = samples[at + index] }
                    ear.take(piece, at: AVAudioFramePosition(at))
                    at += length
                }
                let all = Int((Double(samples.count) / 44_100 - 1.5) / 0.75)
                for _ in 0..<1200 where heard.reports.count < all { try await Task.sleep(for: .milliseconds(50)) }
                var task = RoutineTask(name: "Test", symbol: symbol, minutes: 5)
                task.isHandsFree = true
                var rules = try #require(HandsFree(task)), done: Double?
                for (index, report) in heard.reports.enumerated() where done == nil {
                    let time = 1.5 + Double(index) * 0.75
                    if rules.hear(report, at: Date(timeIntervalSince1970: time)) { done = time }
                }
                let loud = heard.reports.prefix(90).map(\.loudness).reduce(0, +) / 90, soft = heard.reports.suffix(60).map(\.loudness).reduce(0, +) / 60
                print("LOOK \(kind) \(row[0]): \(heard.reports.count) of \(all) reports, \(done.map { "done \(Int($0 - end)) s after the end" } ?? "not done, \(rules.stage), heard \(Int(rules.heard)) s"), loudness \(Int(loud)) then \(Int(soft))")
                ear.stop()
            }
        }
    }
}
