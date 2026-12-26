import SwiftUI
import DawnlineCore

extension SoundSign {
    /// On the card of a task.
    var promise: LocalizedStringKey {
        switch self {
        case .water: "Done by itself when the water stops"
        case .teeth: "Done by itself when you stop brushing"
        case .vacuum: "Done by itself when the vacuum stops"
        }
    }

    func text(_ stage: HandsFree.Stage) -> LocalizedStringKey {
        switch (self, stage) {
        case (_, .waiting): "Ready to listen"
        case (.water, .listening): "Listening for water"
        case (.water, .hearing): "Water is running"
        case (.water, _): "Water is off"
        case (.teeth, .listening): "Listening for brushing"
        case (.teeth, .hearing): "You're brushing"
        case (.teeth, _): "You stopped brushing"
        case (.vacuum, .listening): "Listening for the vacuum"
        case (.vacuum, .hearing): "Vacuum is running"
        case (.vacuum, _): "Vacuum is off"
        }
    }
}

/// Switches it on for one task. Only there for a task that can be heard.
struct HandsFreeRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let sign: SoundSign
    @Binding var isOn: Bool

    var body: some View {
        let isDeaf = isOn && model.isDeaf
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { isOn }, set: { on in
                withAnimation(.smooth(duration: 0.3)) { isOn = on }
                if on { Task { await model.askForMicrophone() } }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hands-free").foregroundStyle(Palette.ink)
                    Text(isDeaf ? "The microphone is off for Dawnline" : sign.promise).font(.footnote).foregroundStyle(isDeaf ? Tint.pink.ink : Palette.soft)
                }
            }
            .tint(Palette.tick)
            .linesSwitches()
            .accessibilityIdentifier("handsFree")
            if isDeaf {
                Button("Turn it on in Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.tick)
                    .buttonStyle(.press(0.97))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .animation(.smooth, value: isDeaf)
    }
}

/// Between the two round buttons while a routine runs: what is heard of the current task. When it falls quiet, someone can still say that they are not done.
struct EarChip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let heard = model.heard {
                content(heard.sign, heard.stage)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(height: 46)
                    // The longer text before it would stick out of the glass while that gets shorter.
                    .clipShape(.capsule)
                    .onGlass(in: .capsule, reacts: false)
                    .transition(.swap(reduceMotion))
            }
        }
        .animation(.smooth(duration: 0.4), value: model.heard)
    }

    @ViewBuilder private func content(_ sign: SoundSign, _ stage: HandsFree.Stage) -> some View {
        if case .ending(let end) = stage {
            HStack(spacing: 6) {
                TimelineView(.periodic(from: end, by: 1)) { context in
                    let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
                    Text("Done in \(left) s").monospacedDigit().contentTransition(.numericText(countsDown: true)).animation(.snappy(duration: 0.3), value: left)
                }
                Button { withAnimation(.smooth(duration: 0.4)) { model.notYet() } } label: {
                    Text("Not yet").fontWeight(.semibold).foregroundStyle(Palette.onInk).padding(.horizontal, 14).frame(height: 36).background(Palette.ink, in: .capsule).contentShape(.rect)
                }
                .buttonStyle(.press(0.94))
                .accessibilityIdentifier("notYet")
            }
            .padding(.leading, 16)
            .padding(.trailing, 5)
        } else {
            HStack(spacing: 8) {
                Image(systemName: stage == .off ? "waveform.slash" : "waveform")
                    .symbolEffect(.variableColor.iterative, isActive: stage == .hearing && !reduceMotion && !TestSupport.isCalm)
                    .contentTransition(.symbolEffect(.replace))
                ZStack(alignment: .leading) { Text(sign.text(stage)).id(stage).transition(.swap(reduceMotion)) }
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ear")
        }
    }
}
