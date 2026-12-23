import SwiftUI
import DawnlineCore

/// Every ready-made routine. Reached from Settings.
struct PresetList: View {
    var body: some View {
        List(RoutinePreset.all) { preset in
            NavigationLink { PresetPage(preset: preset) } label: {
                HStack(spacing: 14) {
                    Badge(symbol: preset.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(preset.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                        Text("\(preset.steps.count) tasks, \(preset.minutes) min").font(.subheadline).foregroundStyle(Palette.soft)
                    }
                }
            }
        }
        .navigationTitle("Ready-made routines")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What a preset holds. Nothing changes until one of the buttons is tapped.
struct PresetPage: View {
    @Environment(AppModel.self) private var model
    let preset: RoutinePreset
    @State private var confirmsReplace = false
    private var mine: [RoutineTask] { model.data.tasks(in: model.todaysProfile.id) }
    private var target: String { model.data.usesProfiles ? model.todaysProfile.name : "my routine" }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    Badge(symbol: preset.symbol, size: 108, scalloped: true, fill: Tint.orange.fill, ink: Tint.orange.ink)
                    Text(preset.name).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                    Text(preset.summary).foregroundStyle(Palette.soft)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 3) {
                    ForEach(Array(preset.steps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: 14) {
                            let tint: Tint = step.isWater ? .blue : .orange
                            Badge(symbol: IconCatalog.match(step.name) ?? preset.symbol, fill: tint.fill, ink: tint.ink)
                            Text(step.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                            Spacer(minLength: 8)
                            Text("\(step.minutes) min").foregroundStyle(Palette.soft).monospacedDigit()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .tile(index, of: preset.steps.count)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("\(preset.minutes) min in all. \(days) You can change everything afterwards.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .background {
            Palette.page
                .overlay(alignment: .top) { LinearGradient(colors: [Palette.dawnTop, Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 360) }
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button(mine.isEmpty ? "Use this routine" : "Add to \(target)") { model.add(preset, replacing: false) }
                    .buttonStyle(MorphButtonStyle())
                    .accessibilityIdentifier("addPreset")
                if !mine.isEmpty {
                    Button("Replace \(target)") { confirmsReplace = true }
                        .buttonStyle(MorphButtonStyle(kind: .tonal, height: 54))
                        .confirmationDialog("Replace your \(mine.count) tasks with this routine?", isPresented: $confirmsReplace, titleVisibility: .visible) {
                            Button("Replace", role: .destructive) { model.add(preset, replacing: true) }
                        }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var days: String {
        switch preset.weekdays {
        case RoutineTask.everyDay: "Every day."
        case [1, 7]: "Saturday and Sunday."
        default: "Monday to Friday."
        }
    }
}

/// The row of presets on the start screen, only there when it was switched on.
struct PresetSuggestions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ready-made routines").sectionTitle()
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(RoutinePreset.all) { preset in
                        Button { model.sheet = .preset(preset) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Badge(symbol: preset.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink).padding(.bottom, 6)
                                Text(preset.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                                Text("\(preset.steps.count) tasks, \(preset.minutes) min").font(.subheadline).foregroundStyle(Palette.soft)
                            }
                            .lineLimit(1)
                            .padding(14)
                            .frame(minWidth: 150, alignment: .leading)
                            .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: 26))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}
