import SwiftUI

extension View {
    /// Asks before something happens. The question comes out of the button that was tapped, in the colours of the page this button is on.
    /// The one iOS has takes the colours of the phone, so over the night a light iPhone would show dark letters on grey.
    /// Every answer has to close it.
    func asks<Answers: View>(_ title: LocalizedStringKey, note: LocalizedStringKey? = nil, when isAsked: Binding<Bool>, @ViewBuilder answers: @escaping () -> Answers) -> some View {
        modifier(Question(title: title, note: note, isAsked: isAsked, answers: answers))
    }
}

private struct Question<Answers: View>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let title: LocalizedStringKey
    let note: LocalizedStringKey?
    @Binding var isAsked: Bool
    let answers: () -> Answers

    func body(content: Content) -> some View {
        content.popover(isPresented: $isAsked) {
            VStack(spacing: 8) {
                Text(title).font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                if let note { Text(note).font(.subheadline).foregroundStyle(Palette.soft) }
                VStack(spacing: 8) { answers().buttonStyle(AnswerStyle()) }.padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(width: 284)
            .environment(\.colorScheme, scheme)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Color(uiColor: UIColor(hex: scheme == .dark ? 0x2B2E42 : 0xFFFFFF)))
        }
    }
}

private struct AnswerStyle: ButtonStyle {
    @Environment(\.corners) private var corners

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(configuration.role == .destructive ? Palette.danger : Palette.ink)
            .background(Palette.ink.opacity(configuration.isPressed ? 0.16 : 0.08), in: CornerShape(corners.button(height: 48, isPressed: configuration.isPressed)))
            .contentShape(.rect)
    }
}
