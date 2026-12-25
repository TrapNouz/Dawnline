import AVFoundation
import SoundAnalysis
import DawnlineCore

/// Listens, and says about once a second what is there.
@MainActor
protocol Ear: AnyObject {
    func start()
    func stop()
}

/// The microphone. iOS looks at each second of sound once and then forgets it: nothing is recorded, and nothing leaves the iPhone.
/// It goes on while the screen is off, or nobody could shower with it.
nonisolated final class Microphone: NSObject, Ear, SNResultsObserving, @unchecked Sendable {
    private let report: @MainActor @Sendable (Sounds) -> Void
    /// Everything that can take a while happens here, one after the other.
    private let queue = DispatchQueue(label: "app.dawnline.ear", qos: .userInitiated)
    private var engine: AVAudioEngine?
    private var analyzer: SNAudioStreamAnalyzer?
    private var isWanted = false, waits = false
    /// How strong the last pieces of sound were. Eight of them are about as long as what iOS looks at.
    private var strengths: [Double] = []
    private var watching: [any NSObjectProtocol] = []

    static var isAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }
    static var isBlocked: Bool { AVAudioApplication.shared.recordPermission == .denied }
    /// Nobody was asked yet.
    static var isUnasked: Bool { AVAudioApplication.shared.recordPermission == .undetermined }
    /// Asks once; later calls return the earlier answer without showing anything.
    static func ask() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    init(report: @escaping @MainActor @Sendable (Sounds) -> Void) {
        self.report = report
        super.init()
        // A phone call takes the microphone away. New headphones change what comes in.
        let center = NotificationCenter.default
        watching = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] news in
                let type = (news.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
                guard let self else { return }
                queue.async { if type == .ended { self.reopen() } else { self.close() } }
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                // iOS has stopped the engine by then. One that still runs has nothing to fear.
                queue.async { if self.engine?.isRunning == false { self.reopen() } }
            }
        ]
    }

    deinit { watching.forEach(NotificationCenter.default.removeObserver) }

    func start() {
        queue.async {
            self.isWanted = true
            self.open()
        }
    }

    func stop() {
        queue.async {
            self.isWanted = false
            self.close()
            // Whatever was playing before may be loud again.
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func reopen() {
        guard isWanted else { return }
        close()
        open()
    }

    private func open() {
        guard isWanted, engine == nil else { return }
        defer { if engine == nil { openLater() } }
        do {
            let session = AVAudioSession.sharedInstance()
            // Music goes on while it listens.
            try session.setCategory(.playAndRecord, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            // Otherwise iOS would mute the sound that says that the time is up.
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
            let engine = AVAudioEngine(), format = engine.inputNode.outputFormat(forBus: 0)
            // Without a microphone there is nothing to connect, and trying it would end the app.
            guard format.sampleRate > 0, format.channelCount > 0 else { return }
            analyzer = try makeAnalyzer(for: format)
            engine.inputNode.installTap(onBus: 0, bufferSize: 8192, format: format) { [weak self] sound, time in self?.take(sound, at: time.sampleTime) }
            engine.prepare()
            try engine.start()
            self.engine = engine
        } catch {
            close()
        }
    }

    /// Something else has the microphone, like a phone call.
    private func openLater() {
        guard !waits else { return }
        waits = true
        queue.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.waits = false
            self?.open()
        }
    }

    private func makeAnalyzer(for format: AVAudioFormat) throws -> SNAudioStreamAnalyzer {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
        request.overlapFactor = 0.5
        let analyzer = SNAudioStreamAnalyzer(format: format)
        try analyzer.add(request, withObserver: self)
        return analyzer
    }

    /// For the app tests: sound comes from them, and no microphone is opened.
    func prepare(for format: AVAudioFormat) throws { try queue.sync { analyzer = try makeAnalyzer(for: format) } }

    /// A piece of sound, some five of them each second.
    func take(_ sound: AVAudioPCMBuffer, at place: AVAudioFramePosition) {
        // Handed over once, and never touched here again.
        nonisolated(unsafe) let sound = sound
        queue.async {
            self.strengths = (self.strengths + [Self.strength(of: sound)]).suffix(8)
            self.analyzer?.analyze(sound, atAudioFramePosition: place)
        }
    }

    private func close() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        analyzer?.removeAllRequests()
        (engine, analyzer) = (nil, nil)
        strengths = []
    }

    private static func strength(of sound: AVAudioPCMBuffer) -> Double {
        guard let samples = sound.floatChannelData?[0], sound.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(sound.frameLength) { sum += samples[index] * samples[index] }
        return Double(sum) / Double(sound.frameLength)
    }

    func request(_ request: any SNRequest, didProduce result: any SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let names = Dictionary(result.classifications.map { ($0.identifier, $0.confidence) }) { first, _ in first }
        let strength = strengths.reduce(0, +) / Double(max(1, strengths.count))
        let sounds = Sounds(names: names, loudness: 10 * log10(max(strength, 1e-10))), report = report
        Task { @MainActor in report(sounds) }
    }
}

/// For the screen tests: three seconds of nothing, nine seconds of what the task sounds like, and then quiet. All of it once the cooldown before the task is over.
@MainActor
final class SampleEar: Ear {
    /// Much faster than a real shower, but slow enough for a busy Mac.
    static let pace = HandsFree.Pace(least: 4, pause: 6, warning: 15)
    private let report: @MainActor @Sendable (Sounds) -> Void
    private let wait: TimeInterval
    private var shower: Task<Void, Never>?

    init(after wait: TimeInterval, report: @escaping @MainActor @Sendable (Sounds) -> Void) {
        self.report = report
        self.wait = wait
    }

    func start() {
        guard shower == nil else { return }
        shower = Task {
            let start = Date.now.addingTimeInterval(wait)
            while true {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                let isLoud = (3..<12).contains(Date.now.timeIntervalSince(start))
                report(Sounds(names: isLoud ? ["water": 0.9, "toothbrush": 0.9, "vacuum_cleaner": 0.9] : [:], loudness: isLoud ? -20 : -60))
            }
        }
    }

    func stop() { shower?.cancel() }
}
