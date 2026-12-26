import SwiftUI

extension View {
    /// Asks before something happens. The question comes out of the button that was tapped, in the colours of the page this button is on.
    /// The one iOS has takes the colours of the phone, so over the night a light iPhone would show dark letters on grey.
    /// Every answer has to set `isAsked` back.
    func asks<Answers: View>(_ title: LocalizedStringKey, note: LocalizedStringKey? = nil, when isAsked: Binding<Bool>, @ViewBuilder answers: @escaping () -> Answers) -> some View {
        modifier(Asks(title: title, note: note, isAsked: isAsked, answers: answers))
    }
}

/// A question that is open, and the button it comes from.
struct Question: Identifiable {
    let id: UUID
    let title: LocalizedStringKey
    let note: LocalizedStringKey?
    let answers: AnyView
    /// Where the button is on the screen.
    let button: CGRect
    /// Of the page, which can be a night on a light iPhone.
    let scheme: ColorScheme
    /// Closes it without an answer.
    let close: () -> Void
}

private struct Asks<Answers: View>: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let title: LocalizedStringKey
    let note: LocalizedStringKey?
    @Binding var isAsked: Bool
    let answers: () -> Answers
    @State private var id = UUID()
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .onChange(of: isAsked) {
                if isAsked {
                    model.question = Question(id: id, title: title, note: note, answers: AnyView(answers()), button: frame, scheme: scheme) { isAsked = false }
                } else {
                    forget()
                }
            }
            // Nobody can answer for something that is gone.
            .onDisappear {
                isAsked = false
                forget()
            }
    }

    private func forget() { if model.question?.id == id { model.question = nil } }
}

/// Lies over the page and its bar. Everything else waits until there is an answer.
struct QuestionLayer: View {
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let question: Question?

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            ZStack {
                if let question {
                    // A tap beside the card means no.
                    Color.black.opacity(0.24).contentShape(.rect).onTapGesture(perform: question.close).accessibilityHidden(true).transition(.opacity)
                    page(question, button: question.button.offsetBy(dx: -origin.x, dy: -origin.y), size: geo.size)
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.32, bounce: 0.22), value: question?.id)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func page(_ question: Question, button: CGRect, size: CGSize) -> some View {
        if typeSize.isAccessibilitySize {
            // Very large text takes the middle of the screen, and scrolls when that is not enough.
            ViewThatFits(in: .vertical) {
                card(question)
                ScrollView { card(question) }
            }
            .frame(width: max(0, size.width - 32))
            .padding(.vertical, 64)
            .frame(width: size.width, height: size.height)
            .transition(.opacity)
        } else {
            beside(button, question, size: size)
        }
    }

    /// The card under its button, or above it when that is far down. It grows out of the button and goes back into it.
    private func beside(_ button: CGRect, _ question: Question, size: CGSize) -> some View {
        let width = min(300, size.width - 32), left = min(max(16, button.midX - width / 2), size.width - 16 - width), isBelow = button.midY < size.height * 0.55
        let edge = isBelow ? button.maxY + 10 : button.minY - 10
        return card(question)
            .frame(width: width)
            .padding(.leading, left)
            .padding(isBelow ? .top : .bottom, isBelow ? edge : size.height - edge)
            .frame(width: size.width, height: size.height, alignment: isBelow ? .topLeading : .bottomLeading)
            .transition(reduceMotion ? .opacity : .scale(scale: 0.3, anchor: UnitPoint(x: button.midX / size.width, y: edge / size.height)).combined(with: .opacity))
    }

    private func card(_ question: Question) -> some View {
        let shape = CornerShape(corners.card()), isDark = question.scheme == .dark
        return VStack(spacing: 8) {
            Text(question.title).font(.headline).foregroundStyle(Palette.ink).lineLimit(4).accessibilityAddTraits(.isHeader)
            if let note = question.note { Text(note).font(.subheadline).foregroundStyle(Palette.soft) }
            VStack(spacing: 8) { question.answers.buttonStyle(AnswerStyle()) }.padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Appearance.shared.isInk ? Palette.sheet : Color(uiColor: UIColor(hex: isDark ? 0x272B45 : 0xFFFFFF)), in: shape)
        .overlay { shape.strokeBorder(Palette.ink.opacity(Appearance.shared.isInk ? 0.3 : 0), lineWidth: 1).allowsHitTesting(false) }
        .overlay { shape.stroke(Color.white.opacity(isDark ? 0.1 : 0), lineWidth: 1).allowsHitTesting(false) }
        .shadow(color: .black.opacity(isDark ? 0.5 : 0.2), radius: 24, y: 10)
        .environment(\.colorScheme, question.scheme)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, question.close)
        // VoiceOver goes to the question.
        .onAppear { UIAccessibility.post(notification: .screenChanged, argument: nil) }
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
