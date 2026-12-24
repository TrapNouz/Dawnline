import SwiftUI
import DawnlineCore

/// A folder as a section: its own row on top, and everything in it unfolding from underneath.
struct FolderGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: FolderSection
    let openUpcoming: () -> Void
    @State private var confirmsRemove = false

    private var folder: TodoFolder { section.folder }
    /// The folder keeps its later to-dos itself.
    private var later: [TodoItem] { folder.keepsUpcoming ? section.upcoming : [] }
    private var leadsToUpcoming: Bool { !folder.keepsUpcoming && section.upcomingCount > 0 }
    private var rowCount: Int { section.items.count + later.count + (leadsToUpcoming ? 1 : 0) + 2 }

    var body: some View {
        VStack(spacing: 3) {
            header.zIndex(1)
            if folder.isOpen {
                ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                    TodoRow(item: item, index: index + 1, count: rowCount).transition(unfold(index))
                }
                if !later.isEmpty {
                    Text("Upcoming").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.soft).accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                        .transition(unfold(section.items.count))
                    ForEach(Array(later.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, index: section.items.count + index + 1, count: rowCount).transition(unfold(section.items.count + index))
                    }
                }
                if leadsToUpcoming { upcomingRow.transition(unfold(section.items.count)) }
                addRow.transition(unfold(section.items.count + later.count))
                ForEach(Array(section.lists.enumerated()), id: \.element.id) { index, list in
                    ListGroup(list: list).padding(.top, 14).transition(unfold(section.items.count + later.count + 1 + index))
                }
            }
        }
        .sensoryFeedback(.selection, trigger: folder.isOpen)
    }

    private func unfold(_ index: Int) -> AnyTransition { .unfold(index, reduceMotion: reduceMotion) }

    /// Leads to what waits for a later day, so an empty folder never looks as if something got lost.
    private var upcomingRow: some View {
        Button(action: openUpcoming) {
            HStack {
                Label("See them in Upcoming", systemImage: "calendar").font(.body.weight(.medium)).foregroundStyle(Palette.soft)
                Spacer(minLength: 8)
                Image(systemName: "arrow.down").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .tile(section.items.count + 1, of: rowCount)
        .accessibilityLabel("\(section.upcomingCount) upcoming in \(folder.name)")
        .accessibilityHint("Goes to Upcoming")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.toggleFolder(folder.id) } } label: {
                HStack(spacing: 14) {
                    Badge(symbol: folder.symbol, scalloped: folder.isOpen, fill: folder.tint.fill, ink: folder.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(folder.name).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                        Text(detail).font(.subheadline).foregroundStyle(section.dueCount > 0 ? Tint.orange.ink : Palette.soft).contentTransition(.numericText())
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Palette.quietInk)
                        .rotationEffect(.degrees(folder.isOpen ? 180 : 0))
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityLabel(folder.name)
            .accessibilityValue("\(detail), \(folder.isOpen ? "open" : "closed")")
            .accessibilityHint(folder.isOpen ? "Closes the folder" : "Opens the folder")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("folder \(folder.name)")
            Menu { menu } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Palette.quietInk).dynamicTypeSize(...DynamicTypeSize.xxLarge).frame(width: 48, height: 52).contentShape(.rect)
            }
            .opensPage(folder.id.uuidString, radius: 20)
            .accessibilityLabel("Options for \(folder.name)")
            // Comes from the button that was tapped.
            .confirmationDialog("Remove “\(folder.name)”?", isPresented: $confirmsRemove, titleVisibility: .visible) {
                Button("Keep what's inside") { withAnimation(.smooth) { model.removeFolder(folder.id, throwingAwayContents: false) } }
                if !section.isEmpty {
                    Button("Throw everything in the bin", role: .destructive) { withAnimation(.smooth) { model.removeFolder(folder.id, throwingAwayContents: true) } }
                }
            } message: {
                if (section.items + section.upcoming).contains(where: { $0.reminderID != nil }) {
                    Text("Throwing everything away also deletes its reminders from Apple's Reminders app.")
                }
            }
        }
        .padding(.leading, 14)
        .padding(.vertical, 9)
        .tile(0, of: folder.isOpen ? rowCount : 1)
        .contextMenu { menu }
    }

    @ViewBuilder private var menu: some View {
        Button("Edit folder", systemImage: "pencil") { model.sheet = .editFolder(folder) }
        if model.data.folders.first?.id != folder.id {
            Button("Move up", systemImage: "arrow.up") { withAnimation(.smooth) { model.change { $0.moveFolder(folder.id, by: -1) } } }
        }
        if model.data.folders.last?.id != folder.id {
            Button("Move down", systemImage: "arrow.down") { withAnimation(.smooth) { model.change { $0.moveFolder(folder.id, by: 1) } } }
        }
        Button("Remove folder", systemImage: "folder.badge.minus", role: .destructive) { confirmsRemove = true }
    }

    private var addRow: some View {
        Button { model.sheet = .newTodo(folder: folder.id) } label: {
            Label("Add to \(folder.name)", systemImage: "plus")
                .font(.body.weight(.medium))
                .foregroundStyle(Palette.tick)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.press(0.98))
        .tile(rowCount - 1, of: rowCount)
        .opensPage("newTodo \(folder.id)", fill: Palette.tile)
    }

    private var detail: String {
        if section.isEmpty { return "Empty" }
        if section.leftCount == 0 {
            guard section.upcomingCount > 0 else { return "All done" }
            return "\(section.items.isEmpty && section.lists.isEmpty ? "Nothing today" : "All done"), \(section.upcomingCount) upcoming"
        }
        return section.dueCount > 0 ? "\(section.leftCount) left, \(section.dueCount) for today" : "\(section.leftCount) left"
    }
}

extension AnyTransition {
    /// Rows come out one after another, from behind the row above.
    static func unfold(_ index: Int, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let place = Double(min(index, 8))
        return .asymmetric(
            insertion: AnyTransition(Unfold(distance: 34 + 8 * place)).animation(.spring(duration: 0.5, bounce: 0.24).delay(0.035 * place)),
            removal: AnyTransition(Unfold(distance: 26 + 6 * place)).animation(.smooth(duration: 0.26))
        )
    }
}

private struct Unfold: Transition {
    let distance: Double

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .scaleEffect(phase.isIdentity ? 1 : 0.95, anchor: .top)
            .offset(y: phase.isIdentity ? 0 : -distance)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}
