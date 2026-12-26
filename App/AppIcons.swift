import SwiftUI
import DawnlineCore

/// The icons drawn by Tools/make_glass_icons.py and Tools/make_icons.py. The first one is the app's own.
enum AppIcon: String, CaseIterable, Identifiable {
    case dawn, white, steps
    case whiteLines, goldLines
    case dark, light, automatic, glass
    case sunTimer, dSwitch, dawnLines, newPage, halfSun, letterD, oneLine, firstLight, done, comet, reflection, sunrise, dawnCrystal

    /// The icons of liquid glass, and the ones behind "Show more icons".
    static let main: [AppIcon] = [.dawn, .white, .steps, .whiteLines, .goldLines]
    static let more = allCases.filter { !main.contains($0) }

    var id: Self { self }
    private var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    /// The name iOS knows it by. Nil is the app's own icon.
    var alternateName: String? {
        switch self {
        case .dawn: nil
        // It was the app's own icon up to 2.0, and keeps its name.
        case .dark: "AppIcon"
        default: "AppIcon" + name
        }
    }
    var preview: String { "Icon" + name }

    var title: LocalizedStringKey {
        switch self {
        case .dawn: "Dawn"
        case .white: "White"
        case .steps: "Steps"
        case .whiteLines: "White lines"
        case .goldLines: "Gold lines"
        // The four looks of the Rising switch.
        case .dark: "Switch dark"
        case .light: "Switch light"
        case .automatic: "Switch auto"
        case .glass: "Switch glass"
        case .sunTimer: "Sun timer"
        case .dSwitch: "D switch"
        case .dawnLines: "Dawn lines"
        case .newPage: "New page"
        case .halfSun: "Half sun"
        case .letterD: "Letter D"
        case .oneLine: "One line"
        case .firstLight: "First light"
        case .done: "Done"
        case .comet: "Comet"
        case .reflection: "Reflection"
        case .sunrise: "Sunrise"
        case .dawnCrystal: "Dawn Crystal"
        }
    }

    /// The level that unlocks it. Nil when everyone can pick it.
    var level: Int? { self == .dawnCrystal ? 50 : nil }

    /// Nil when it is one from an earlier version, so that every icon here can be picked.
    @MainActor static var current: AppIcon? { allCases.first { $0.alternateName == UIApplication.shared.alternateIconName } }
}

/// Lets someone choose the icon on their Home Screen.
struct AppIconPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var current = AppIcon.current
    /// Open from the start when the icon in use is one of them.
    @State private var showsMore = AppIcon.current.map(AppIcon.more.contains) ?? false
    /// iOS can take a few seconds.
    @State private var changing: AppIcon?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                choice(.dawn)
                rows(Array(AppIcon.main.dropFirst()), of: 2) { choice($0) }
                VStack(spacing: 0) {
                    moreButton
                    if showsMore {
                        rows(AppIcon.more, of: typeSize.isAccessibilitySize ? 2 : 4, spacing: 16) { smallChoice($0) }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 18)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -14)))
                    }
                }
                .frame(maxWidth: .infinity)
                .onCard(Palette.tile)
                .clipShape(CornerShape(corners.card()))
                Text(showsMore ? "Switch auto is light or dark, like your Home Screen. iOS shows a short message when the icon changes." : "iOS shows a short message when the icon changes.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
            }
            .padding(16)
        }
        .background(Palette.page.ignoresSafeArea())
        .navigationTitle("App icon")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: current)
        .alert("The icon could not be changed", isPresented: $failed) { Button("OK", role: .cancel) {} } message: { Text("Please try again in a moment.") }
    }

    private func rows(_ icons: [AppIcon], of count: Int, spacing: CGFloat = 14, @ViewBuilder cell: @escaping (AppIcon) -> some View) -> some View {
        VStack(spacing: spacing) {
            ForEach(Array(stride(from: 0, to: icons.count, by: count)), id: \.self) { start in
                HStack(alignment: .top, spacing: count > 2 ? 4 : 14) { ForEach(icons[start..<min(start + count, icons.count)]) { cell($0) } }
            }
        }
    }

    private var moreButton: some View {
        Button { withAnimation(.smooth(duration: 0.35)) { showsMore.toggle() } } label: {
            HStack {
                Text(showsMore ? "Show fewer icons" : "Show more icons").font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Spacer()
                Image(systemName: "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.soft).rotationEffect(.degrees(showsMore ? 180 : 0))
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 58)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("moreIcons")
    }

    private func smallChoice(_ icon: AppIcon) -> some View {
        let on = icon == current, level = icon.level.flatMap { model.data.journey.level < $0 ? $0 : nil }
        return Button { pick(icon) } label: {
            VStack(spacing: 8) {
                Image(icon.preview).resizable().scaledToFit().frame(width: 60, height: 60)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .overlay {
                        if level != nil {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.black.opacity(0.38))
                            Image(systemName: "lock.fill").font(.body.weight(.semibold)).foregroundStyle(.white)
                        }
                    }
                    .overlay { if changing == icon { ProgressView().tint(.white).frame(width: 60, height: 60).background(.black.opacity(0.35), in: .rect(cornerRadius: 14, style: .continuous)) } }
                    .padding(4)
                    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
                Text(level.map { "Level \($0)" } ?? icon.title).font(.footnote.weight(on ? .semibold : .regular)).foregroundStyle(on ? Palette.ink : Palette.soft).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        // The plain style would fade the locked one until nobody can see it.
        .buttonStyle(.press(0.95))
        .modifier(IconLabel(icon: icon, isOn: on, isChanging: changing == icon))
        .accessibilityHint(level.map { "Level \($0) unlocks it" } ?? "")
        .disabled(level != nil)
    }

    private func choice(_ icon: AppIcon) -> some View {
        let on = icon == current
        return Button { pick(icon) } label: {
            VStack(spacing: 12) {
                Image(icon.preview).resizable().scaledToFit().frame(width: 96, height: 96).shadow(color: .black.opacity(0.14), radius: 10, y: 5)
                HStack(spacing: 8) {
                    Text(icon.title).font(.body.weight(on ? .semibold : .medium)).foregroundStyle(Palette.ink)
                    if changing == icon { ProgressView().controlSize(.small) }
                    else if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.tick).transition(.scale.combined(with: .opacity)) }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .onCard(Palette.tile)
            .overlay { CornerShape(corners.card()).strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .modifier(IconLabel(icon: icon, isOn: on, isChanging: changing == icon))
    }

    private func pick(_ icon: AppIcon) {
        guard icon != current, changing == nil else { return }
        changing = icon
        Task {
            defer { changing = nil }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                withAnimation(.spring(duration: 0.35, bounce: 0.3)) { current = icon }
            } catch {
                failed = true
            }
        }
    }
}

private struct IconLabel: ViewModifier {
    let icon: AppIcon
    let isOn: Bool
    let isChanging: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(icon.title)
            .accessibilityValue(isChanging ? "Changing" : "")
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("icon \(icon.rawValue)")
    }
}
