import SwiftUI
import DawnlineCore

/// Where things are on screen, so a deleted to-do can fly from its row into the bin.
@MainActor @Observable
final class Trash {
    struct Flight: Identifiable {
        let id = UUID()
        let title: String
        let symbol: String
        let tint: Tint
        let start: Place
    }

    /// Where a row is, and the colours it has there: by night it is dark, whatever the iPhone is.
    struct Place {
        let frame: CGRect
        let scheme: ColorScheme
        let ground: CardGround
    }

    static let flightTime = 0.95

    private(set) var flights: [Flight] = []
    private(set) var isOpen = false
    /// Goes up each time something lands.
    private(set) var landings = 0
    @ObservationIgnored var rows: [UUID: Place] = [:]
    @ObservationIgnored var bin: CGRect = .zero

    /// `start` is where its row was just before it left the screen.
    func throwIn(_ item: BinItem, from start: Place?) {
        guard let start, bin != .zero, !UIAccessibility.isReduceMotionEnabled else {
            landings += 1
            return
        }
        let flight = Flight(title: item.title, symbol: item.symbol, tint: item.tint, start: start)
        flights.append(flight)
        Task {
            try? await Task.sleep(for: .seconds(Self.flightTime * 0.3))
            isOpen = true
            try? await Task.sleep(for: .seconds(Self.flightTime * 0.68))
            flights.removeAll { $0.id == flight.id }
            landings += 1
            isOpen = !flights.isEmpty
        }
    }
}

extension View {
    /// Remembers where this row is, for the flight into the bin.
    func tracksPlace(of id: UUID, in trash: Trash) -> some View {
        modifier(TracksPlace(id: id, trash: trash))
    }
}

private struct TracksPlace: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardGround) private var ground
    let id: UUID
    let trash: Trash
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { (frame, trash.rows[id]) = ($0, .init(frame: $0, scheme: scheme, ground: ground)) }
            // By then the same row can be somewhere else already.
            .onDisappear { if trash.rows[id]?.frame == frame { trash.rows[id] = nil } }
    }
}

// MARK: The flight

struct FlightLayer: View {
    let trash: Trash

    var body: some View {
        let early = TryOut.has("-bodyRead") ? trash.flights : []
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            if TryOut.has("-label") { Text("F\(trash.flights.count) L\(trash.landings) \(Int(origin.x)) \(Int(origin.y))").font(.headline).foregroundStyle(.red).position(x: 200, y: 150) }
            if TryOut.has("-ownClock") {
                ForEach(trash.flights) { flight in
                    ClockCard(flight: flight, start: flight.start.frame.offsetBy(dx: -origin.x, dy: -origin.y), bin: trash.bin.offsetBy(dx: -origin.x, dy: -origin.y))
                }
            } else {
            ForEach(TryOut.has("-bodyRead") ? early : trash.flights) { flight in
                FlyingCard(flight: flight, start: flight.start.frame.offsetBy(dx: -origin.x, dy: -origin.y), bin: trash.bin.offsetBy(dx: -origin.x, dy: -origin.y))
            }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The row folds up around its icon, swings over the bin and drops in.
private struct FlyingCard: View {
    @Environment(\.corners) private var corners
    let flight: Trash.Flight
    let start: CGRect
    let bin: CGRect
    @State private var isFlying = false

    private struct Pose {
        var x: CGFloat
        var y: CGFloat
        var width: CGFloat
        var height: CGFloat
        var text = 1.0
        var scale = 1.0
        var angle = 0.0
        var opacity = 1.0
    }

    private var top: CGFloat { min(start.midY - 30, bin.midY - 150) }

    var body: some View {
        KeyframeAnimator(initialValue: Pose(x: start.midX, y: start.midY, width: start.width, height: start.height), trigger: isFlying) { pose in
            HStack(spacing: 14) {
                Badge(symbol: flight.symbol, fill: flight.tint.fill, ink: flight.tint.ink)
                Text(flight.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(1).fixedSize().opacity(pose.text)
            }
            .padding(.leading, 8 + 6 * pose.text)
            .frame(width: max(1, pose.width), height: max(1, pose.height), alignment: .leading)
            .background(Palette.card(Palette.tile, on: flight.start.ground))
            .clipShape(CornerShape(corners.card()))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
            .environment(\.colorScheme, flight.start.scheme)
            .rotationEffect(.degrees(pose.angle))
            .scaleEffect(pose.scale)
            .opacity(pose.opacity)
            .position(x: pose.x, y: pose.y)
        } keyframes: { _ in
            KeyframeTrack(\.width) { CubicKeyframe(60, duration: 0.32) }
            KeyframeTrack(\.height) { CubicKeyframe(60, duration: 0.32) }
            KeyframeTrack(\.text) { LinearKeyframe(0, duration: 0.2) }
            KeyframeTrack(\.x) {
                LinearKeyframe(start.midX, duration: 0.16)
                CubicKeyframe(bin.midX, duration: 0.56)
            }
            KeyframeTrack(\.y) {
                CubicKeyframe(start.midY - 8, duration: 0.16)
                CubicKeyframe(top, duration: 0.32)
                CubicKeyframe(bin.midY - 40, duration: 0.28)
                CubicKeyframe(bin.midY + 2, duration: 0.17)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(1.03, duration: 0.14)
                CubicKeyframe(0.9, duration: 0.34)
                CubicKeyframe(0.46, duration: 0.28)
                CubicKeyframe(0.2, duration: 0.17)
            }
            KeyframeTrack(\.angle) {
                CubicKeyframe(-7, duration: 0.3)
                CubicKeyframe(16, duration: 0.46)
                CubicKeyframe(24, duration: 0.17)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1, duration: 0.84)
                LinearKeyframe(0, duration: 0.09)
            }
        }
        .onAppear { isFlying = true }
    }
}

// MARK: The bin

/// Drawn by hand, because the lid of the system's symbol does not open.
struct BinIcon: View {
    var isOpen = false

    var body: some View {
        VStack(spacing: 2) {
            VStack(spacing: 0) {
                UnevenRoundedRectangle(topLeadingRadius: 2.5, topTrailingRadius: 2.5).frame(width: 7, height: 2.5)
                Capsule().frame(width: 20, height: 3)
            }
            .rotationEffect(.degrees(isOpen ? 38 : 0), anchor: .bottomTrailing)
            .offset(x: isOpen ? 2 : 0, y: isOpen ? -3 : 0)
            BinBody()
                .frame(width: 17, height: 17)
                .overlay {
                    HStack(spacing: 2.6) { ForEach(0..<3, id: \.self) { _ in Capsule().frame(width: 1.5, height: 9) } }
                        .foregroundStyle(Palette.page)
                }
        }
        .foregroundStyle(Palette.ink)
        .animation(.spring(duration: 0.35, bounce: 0.45), value: isOpen)
        .accessibilityHidden(true)
    }
}

private struct BinBody: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = rect.width * 0.1, radius: CGFloat = 3.5
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX - inset, y: rect.maxY), tangent2End: CGPoint(x: rect.midX, y: rect.maxY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX + inset, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
            path.closeSubpath()
        }
    }
}

/// The bin in the bottom bar. Its place is always kept, so a flight knows where to land the first time too.
struct BinButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let trash = model.trash
        let count = model.data.bin.count
        let shows = model.page == .todo && (count > 0 || !trash.flights.isEmpty)
        Button { model.sheet = .bin } label: {
            BinIcon(isOpen: trash.isOpen)
                .frame(width: 52, height: 52)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .opensPage("bin", radius: 26)
        .keyframeAnimator(initialValue: 1.0, trigger: trash.landings) { bin, squeeze in
            bin.scaleEffect(x: 2 - squeeze, y: squeeze, anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(reduceMotion ? 1 : 0.86, duration: 0.1)
            SpringKeyframe(1, duration: 0.45, spring: .bouncy)
        }
        .scaleEffect(shows ? (trash.isOpen ? 1.1 : 1) : 0.4)
        .opacity(shows ? 1 : 0)
        .animation(.spring(duration: 0.4, bounce: 0.35), value: shows)
        .animation(.spring(duration: 0.35, bounce: 0.35), value: trash.isOpen)
        .frame(width: 52, height: 52)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { trash.bin = $0 }
        .disabled(!shows)
        .accessibilityHidden(!shows)
        .accessibilityLabel("Bin")
        .accessibilityValue(count == 1 ? "1 item" : "\(count) items")
        .accessibilityIdentifier("bin")
        .sensoryFeedback(.impact(weight: .medium), trigger: trash.landings)
    }
}

// MARK: What is in the bin

struct BinSheet: View {
    var body: some View {
        NavigationStack {
            BinPage().toolbar { ToolbarItem(placement: .confirmationAction) { DoneButton() } }
        }
    }
}

struct BinPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsEmpty = false
    /// A shorter time that would delete something right away, waiting for a yes.
    @State private var pendingDays: Int?

    private var keepDays: Binding<Int> {
        Binding(get: { model.data.binSettings.keepDays ?? 0 }, set: { days in
            let new = days == 0 ? nil : days
            if model.data.expired(keepDays: new, now: .now, calendar: model.calendar).isEmpty {
                model.change { $0.binSettings.keepDays = new }
            } else {
                pendingDays = days
            }
        })
    }

    var body: some View {
        List {
            Section {
                if model.data.bin.isEmpty {
                    ContentUnavailableView {
                        VStack(spacing: 14) {
                            BinIcon().scaleEffect(2).frame(width: 60, height: 60)
                            Text("The bin is empty")
                        }
                    } description: {
                        Text("To-dos and lists you delete wait here, so you can get them back.")
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(model.data.bin) { row($0) }
            }
            Section {
                Picker("Delete forever after", selection: keepDays) {
                    ForEach(BinSettings.choices, id: \.self) { days in
                        Text(days.map { $0 == 1 ? "1 day" : "\($0) days" } ?? "Never").tag(days ?? 0)
                    }
                }
                .accessibilityIdentifier("keepDays")
            } footer: {
                Text(model.data.binSettings.keepDays == nil ? "Things stay in the bin until you empty it." : "The bin empties itself. After that, nothing can be recovered.")
            }
            Section {
                Toggle("Throw away finished to-dos", isOn: Binding(get: { model.data.binSettings.takesFinished }, set: { on in
                    model.change { $0.binSettings.takesFinished = on }
                }))
                .accessibilityIdentifier("takesFinished")
            } footer: {
                Text("When you tick a to-do, it drops into the bin. Ones that repeat, or come from Reminders, stay.")
            }
        }
        .animation(.smooth, value: model.data.bin.count)
        .navigationTitle("Bin")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !model.data.bin.isEmpty {
                    Button("Empty", role: .destructive) { confirmsEmpty = true }
                        .tint(.red)
                        .confirmationDialog("Delete everything in the bin forever?", isPresented: $confirmsEmpty, titleVisibility: .visible) {
                            Button("Empty bin", role: .destructive) { withAnimation(.smooth) { model.change { $0.emptyBin() } } }
                        }
                }
            }
        }
        .alert("Delete now?", isPresented: Binding(get: { pendingDays != nil }, set: { if !$0 { pendingDays = nil } }), presenting: pendingDays) { days in
            Button("Delete", role: .destructive) {
                model.change { $0.binSettings.keepDays = days }
                model.tick()
            }
            Button("Cancel", role: .cancel) {}
        } message: { days in
            let count = model.data.expired(keepDays: days, now: .now, calendar: model.calendar).count
            Text("\(count == 1 ? "1 thing in the bin is" : "\(count) things in the bin are") older than that and will be deleted forever.")
        }
    }

    private func row(_ item: BinItem) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: item.symbol, fill: item.tint.fill, ink: item.tint.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(detail(item)).font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 4)
            Button { withAnimation(.smooth) { model.change { $0.restore(item.id) } } } label: {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.toneInk)
                    .frame(width: 44, height: 44)
                    .background(Palette.tone, in: .circle)
            }
            .buttonStyle(.press(0.85))
            .accessibilityLabel("Put back \(item.title)")
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.smooth) { model.change { $0.deleteForever(item.id) } } }
        }
    }

    private func detail(_ item: BinItem) -> String {
        guard let deadline = model.data.binDeadline(item, calendar: model.calendar) else {
            return "Deleted \(item.deletedAt.formatted(.dateTime.day().month(.abbreviated)))"
        }
        let days = model.calendar.dateComponents([.day], from: model.calendar.startOfDay(for: .now), to: model.calendar.startOfDay(for: deadline)).day ?? 0
        return days < 1 ? "Gone later today" : days == 1 ? "Gone tomorrow" : "Gone in \(days) days"
    }
}
