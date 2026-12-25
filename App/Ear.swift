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
    /// The app tests hand over the sound themselves.
    private let opens: Bool
    private var engine: AVAudioEngine?
    private var analyzer: (from: SNAudioStreamAnalyzer, format: AVAudioFormat)?
    private var isWanted = false
    /// Whether another try is planned, and how many seconds after the last one.
    private var triesAgain = false, pause = 0.0
    /// How strong the last pieces of sound were. Eight of them are about as long as what iOS looks at.
    private var strengths: [Double] = []
    private var watching: [any NSObjectProtocol] = []

    static var isAllowed: Bool { AVAudioApplication.shared.recordPermission == .granted }
    static var isBlocked: Bool { AVAudioApplication.shared.recordPermission == .denied }
    /// Nobody was asked yet.
    static var isUnasked: Bool { AVAudioApplication.shared.recordPermission == .undetermined }
    /// Asks once; later calls return the earlier answer without showing anything.
    static func ask() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    init(opens: Bool = true, report: @escaping @MainActor @Sendable (Sounds) -> Void) {
        self.report = report
        self.opens = opens
        super.init()
        // A phone call takes the microphone away. New headphones change what comes in, and once in a while iOS starts all of its sound anew.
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
            },
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                queue.async { self.reopen() }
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
            if self.opens { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }

    private func reopen() {
        close()
        open()
    }

    private func open() {
        guard isWanted, opens, engine == nil else { return }
        let session = AVAudioSession.sharedInstance(), new = AVAudioEngine()
        // Music goes on while it listens. The second line keeps the sound that says that the time is up.
        let isOpen = (try? session.setCategory(.playAndRecord, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])) != nil
            && (try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)) != nil
            && (try? session.setActive(true)) != nil
            && session.isInputAvailable
            && openMicrophone(new) { [weak self] sound, time in self?.take(sound, at: time.sampleTime) }
        guard isOpen else {
            closeMicrophone(new)
            return openLater()
        }
        engine = new
        pause = 0
    }

    /// Something else has the microphone, like a phone call. Soon at first, then every ten seconds.
    private func openLater() {
        guard !triesAgain else { return }
        triesAgain = true
        pause = min(10, max(1, pause * 2))
        queue.asyncAfter(deadline: .now() + pause) { [weak self] in
            self?.triesAgain = false
            self?.open()
        }
    }

    private func close() {
        if let engine { closeMicrophone(engine) }
        analyzer?.from.removeAllRequests()
        (engine, analyzer) = (nil, nil)
        strengths = []
    }

    /// A piece of sound.
    func take(_ sound: AVAudioPCMBuffer, at place: AVAudioFramePosition) {
        // Handed over once, and never touched here again.
        nonisolated(unsafe) let sound = sound
        queue.async {
            guard self.isWanted else { return }
            if self.analyzer?.format != sound.format { self.analyzer = self.makeAnalyzer(for: sound.format).map { ($0, sound.format) } }
            self.strengths = (self.strengths + [Self.strength(of: sound)]).suffix(8)
            self.analyzer?.from.analyze(sound, atAudioFramePosition: place)
        }
    }

    private func makeAnalyzer(for format: AVAudioFormat) -> SNAudioStreamAnalyzer? {
        guard let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        request.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
        request.overlapFactor = 0.5
        let analyzer = SNAudioStreamAnalyzer(format: format)
        return (try? analyzer.add(request, withObserver: self)) == nil ? nil : analyzer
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
