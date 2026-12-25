import AVFoundation
import Testing
import DawnlineCore
@testable import Dawnline

/// The real microphone code. Only the sound comes from here, because a Mac in a data centre hears nothing.
@MainActor
@Suite(.serialized) struct EarTests {
    @MainActor private final class Heard { var reports: [Sounds] = [] }

    /// In pieces, as an iPhone hands them over.
    private func play(_ samples: [Float], rate: Double, channels: AVAudioChannelCount, into ear: Microphone) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
        ear.start()
        var place = 0
        while place < samples.count {
            let length = min(8192, samples.count - place), piece = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192))
            piece.frameLength = AVAudioFrameCount(length)
            for channel in 0..<Int(channels) { for index in 0..<length { piece.floatChannelData?[channel][index] = samples[place + index] } }
            ear.take(piece, at: AVAudioFramePosition(place))
            place += length
        }
    }

    private func wait(_ seconds: Double, for isReady: () -> Bool) async throws {
        for _ in 0..<Int(seconds * 20) where !isReady() { try await Task.sleep(for: .milliseconds(50)) }
    }

    @Test(arguments: [(48_000.0, AVAudioChannelCount(1)), (44_100, 2), (16_000, 1)])
    func soundIsNamedAndMeasured(rate: Double, channels: AVAudioChannelCount) async throws {
        let heard = Heard(), ear = Microphone(opens: false) { heard.reports.append($0) }
        // Six seconds of a tone. Its strength is known: half of its height squared, which is 23 decibels below the loudest.
        try play((0..<Int(rate * 6)).map { 0.1 * sin(Float($0) / Float(rate) * 440 * 2 * .pi) }, rate: rate, channels: channels, into: ear)
        try await wait(20) { heard.reports.count >= 7 }
        #expect((6...8).contains(heard.reports.count), "about one every 0.75 seconds: \(heard.reports.count)")
        #expect(heard.reports.allSatisfy { $0.names.count > 100 && abs($0.loudness + 23) < 1 }, "\(heard.reports.map(\.loudness))")
        for symbol in ["shower.fill", "mouth.fill", "robotic.vacuum.fill"] {
            var task = RoutineTask(name: "Test", symbol: symbol, minutes: 5)
            task.isHandsFree = true
            var rules = try #require(HandsFree(task))
            for (index, report) in heard.reports.enumerated() { _ = rules.hear(report, at: Date(timeIntervalSince1970: Double(index) * 0.75)) }
            #expect(rules.stage == .listening, "a tone is no water, no toothbrush and no vacuum cleaner")
        }
        ear.stop()
    }

    /// From the real microphone to the rules, and not a moment longer than it is asked for.
    @Test func theRealMicrophoneIsHeardAndClosed() async throws {
        let heard = Heard(), ear = Microphone { heard.reports.append($0) }
        ear.start()
        try await wait(15) { heard.reports.count >= 4 }
        let hasOne = AVAudioSession.sharedInstance().isInputAvailable
        print("LOOK the microphone of this machine: \(hasOne), \(heard.reports.count) reports, loudness \(heard.reports.map { Int($0.loudness) })")
        if hasOne { #expect(heard.reports.count >= 4 && heard.reports.allSatisfy { $0.names.count > 100 }) }
        ear.stop()
        // One can still be on its way.
        try await Task.sleep(for: .milliseconds(500))
        let last = heard.reports.count
        try await Task.sleep(for: .seconds(3))
        #expect(heard.reports.count == last, "nobody listens any more")
    }

    /// The real microphone, opened and closed at the worst moments. iOS ends an app that does this without care.
    @Test func openingAndClosingIsSafe() async throws {
        let heard = Heard()
        for turn in 0..<8 {
            let ear = Microphone { heard.reports.append($0) }
            ear.start()
            ear.start()
            try await Task.sleep(for: .milliseconds(turn % 2 == 0 ? 700 : 30))
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue])
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: nil)
            NotificationCenter.default.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
            try await Task.sleep(for: .milliseconds(turn % 3 == 0 ? 1500 : 50))
            ear.stop()
        }
        try await Task.sleep(for: .milliseconds(500))
    }
}
