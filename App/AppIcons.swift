import SwiftUI
import DawnlineCore

/// The icons drawn by Tools/make_icons.py. The first one is the app's own and follows the Home Screen.
enum AppIcon: String, CaseIterable, Identifiable {
    case automatic, light, dark, glass

    var id: Self { self }
    /// The name iOS knows it by. Nil is the app's own icon.
    var alternateName: String? { self == .automatic ? nil : "AppIcon" + rawValue.capitalized }
    var preview: String { "Icon" + rawValue.capitalized }

    var title: LocalizedStringKey {
        switch self {
        case .automatic: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        case .glass: "Glass"
        }
    }

    @MainActor static var current: AppIcon { allCases.first { $0.alternateName == UIApplication.shared.alternateIconName } ?? .automatic }
}

/// Lets someone choose the icon on their Home Screen.
struct AppIconPage: View {
    @State private var current = AppIcon.current
    /// iOS can take a few seconds.
    @State private var changing: AppIcon?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach([[AppIcon.automatic, .light], [.dark, .glass]], id: \.self) { row in
                    HStack(spacing: 14) { ForEach(row) { choice($0) } }
                }
                Text("Automatic is light or dark, like your Home Screen. iOS shows a short message when the icon changes.")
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
            .background(Palette.tile, in: .rect(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Palette.tick, lineWidth: on ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(icon.title)
        .accessibilityValue(changing == icon ? "Changing" : "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("icon \(icon.rawValue)")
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
