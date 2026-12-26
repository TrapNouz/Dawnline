import SwiftUI
import DawnlineCore

/// What was done in Quick, day by day. One tap starts the same one again.
struct QuickHistoryPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsClear = false

    var body: some View {
        let days = model.quickDays
        NavigationStack {
            PlainList {
                if days.isEmpty {
                    ContentUnavailableView {
                        Label("No history yet", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Quick tasks that are over show up here.")
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(days) { day in
                    Section {
                        ForEach(day.records) { row($0) }
                    } header: {
                        Text(title(of: day.day))
                    } footer: {
                        if day == days.last { Text("Kept for \(QuickRecord.days) days, only on this iPhone.") }
                    }
                }
            }
            .animation(.smooth, value: days)
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !days.isEmpty {
                        Button("Clear", role: .destructive) { confirmsClear = true }
                            .tint(.red)
                            .accessibilityIdentifier("clearHistory")
                            .confirmationDialog("Clear the history of Quick?", isPresented: $confirmsClear, titleVisibility: .visible) {
                                Button("Clear history", role: .destructive) { model.change { $0.clearQuickHistory(now: .now) } }
                            }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { DoneButton() }
            }
        }
    }

    private func row(_ record: QuickRecord) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: record.symbol, fill: Tint.orange.fill, ink: Tint.orange.ink)
                .overlay(alignment: .bottomTrailing) { if record.isDone { tick } }
            VStack(alignment: .leading, spacing: 2) {
                Text(record.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(3)
                Text("\(record.isDone ? "Done" : "Ended") at \(record.ended.formatted(date: .omitted, time: .shortened)), after \(record.lengthText)").font(.subheadline).foregroundStyle(Palette.soft)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button { model.startAgain(record) } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.toneInk)
                    .frame(width: 44, height: 44)
                    .background(Palette.tone, in: .circle)
            }
            .buttonStyle(.press(0.85))
            .accessibilityLabel("Start \(record.name) again")
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { model.change { $0.removeFromQuickHistory(record.id, now: .now) } }
        }
    }

    /// Someone ticked it. The others ran until their time was up.
    private var tick: some View {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(Palette.tick, in: .circle)
            .overlay { Circle().strokeBorder(Palette.sheet, lineWidth: 1.5) }
            .offset(x: 3, y: 3)
            .accessibilityHidden(true)
    }

    private func title(of day: Date) -> String {
        let calendar = model.calendar
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
