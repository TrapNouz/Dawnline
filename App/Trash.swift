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
        /// Where its row was, and the colours it had.
        let start: CGRect
        let scheme: ColorScheme
        let ground: CardGround
        /// It waits for a picture that takes long, so that nothing of the flight is skipped.
        let clock: DawnClock
        let since: Date
    }

    /// Where a row is, and the colours it has there: by night it is dark, whatever the iPhone is.
    struct Place {
        let frame: CGRect
        let scheme: ColorScheme
        let ground: CardGround
        /// What a row turns to when it is ticked.
        let land: DawnGround
    }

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
        let clock = DawnClock(), since = clock.start(at: .now), isLit = start.ground == .night && item.isDone
        let flight = Flight(title: item.title, symbol: item.symbol, tint: item.tint, start: start.frame, scheme: isLit ? start.land.scheme : start.scheme,
                            ground: isLit ? start.land.cards : start.ground, clock: clock, since: since)
        flights.append(flight)
        Task {
            _ = await clock.waits(until: since + BinFlight.lid)
            isOpen = true
            _ = await clock.waits(until: since + BinFlight.length)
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
    @Environment(\.land) private var land
    let id: UUID
    let trash: Trash
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { (frame, trash.rows[id]) = ($0, .init(frame: $0, scheme: scheme, ground: ground, land: land)) }
            // By then the same row can be somewhere else already.
            .onDisappear { if trash.rows[id]?.frame == frame { trash.rows[id] = nil } }
    }
}

// MARK: The flight

struct FlightLayer: View {
    let flights: [Trash.Flight]
    let bin: CGRect

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            ForEach(flights) { flight in
                FlyingCard(flight: flight, start: flight.start.offsetBy(dx: -origin.x, dy: -origin.y), bin: bin.offsetBy(dx: -origin.x, dy: -origin.y))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The row on its way, see `BinFlight`.
private struct FlyingCard: View {
    @Environment(\.corners) private var corners
    let flight: Trash.Flight
    let start: CGRect
    let bin: CGRect

    var body: some View {
        let way = BinFlight(row: Spot(Double(start.midX), Double(start.midY)), width: Double(start.width), height: Double(start.height), bin: Spot(Double(bin.midX), Double(bin.midY)))
        TimelineView(.animation(minimumInterval: nil, paused: false)) { time in
            let pose = way.pose(at: flight.clock.picture(at: time.date).timeIntervalSince(flight.since))
            HStack(spacing: 14) {
                Badge(symbol: flight.symbol, fill: flight.tint.fill, ink: flight.tint.ink)
                Text(flight.title).font(.body.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(1).fixedSize().opacity(pose.title)
            }
            .padding(.leading, CGFloat(8 + 6 * pose.title))
            .frame(width: CGFloat(max(1, pose.width)), height: CGFloat(max(1, pose.height)), alignment: .leading)
            .background(Palette.card(Palette.tile, on: flight.ground))
            .clipShape(CornerShape(corners.card()))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
            .environment(\.colorScheme, flight.scheme)
            .rotationEffect(.degrees(pose.angle))
            .scaleEffect(CGFloat(pose.scale))
            .opacity(pose.opacity)
            .position(x: CGFloat(pose.x), y: CGFloat(pose.y))
        }
    }
}

// MARK: The bin

/// Drawn by hand, because the lid of the system's symbol does not open.
struct BinIcon: View {
    var isOpen = false
    /// Only its outline, as thin as everything in Ink.
    private var isInk: Bool { Appearance.shared.isInk }

    var body: some View {
        VStack(spacing: 2) {
            VStack(spacing: 0) {
                UnevenRoundedRectangle(topLeadingRadius: 2.5, topTrailingRadius: 2.5).frame(width: 7, height: isInk ? 1.6 : 2.5)
                Capsule().frame(width: 20, height: isInk ? 1.6 : 3)
            }
            .rotationEffect(.degrees(isOpen ? 38 : 0), anchor: .bottomTrailing)
            .offset(x: isOpen ? 2 : 0, y: isOpen ? -3 : 0)
            ZStack { if isInk { BinBody().stroke(Palette.ink, lineWidth: 1.5) } else { BinBody() } }
                .frame(width: 17, height: 17)
                .overlay {
                    HStack(spacing: 2.6) { ForEach(0..<(isInk ? 2 : 3), id: \.self) { _ in Capsule().frame(width: 1.5, height: 9) } }
                        .foregroundStyle(isInk ? Palette.ink : Palette.page)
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
        // In Ink it is only the bin itself.
        .modifier(RoundGlass())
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

/// Round glass, but in Ink only the symbol.
struct RoundGlass: ViewModifier {
    func body(content: Content) -> some View { if Appearance.shared.isInk { content } else { content.onGlass(in: .circle) } }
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
        PlainList {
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
