import SwiftUI
import DawnlineCore

/// A folder as a section: its own row on top, and everything in it unfolding from underneath.
struct FolderGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: FolderSection
    @State private var confirmsRemove = false

    private var folder: TodoFolder { section.folder }
    private var hasUpcoming: Bool { !section.upcoming.isEmpty && model.data.todoView.upcomingIsInFolders }
    private var rowCount: Int { section.items.count + (hasUpcoming ? 1 : 0) + 2 }
    /// Holds an open folder and everything in it together, where that is more than one card.
    private var hasFrame: Bool { folder.isOpen && (!corners.joinsRows || !section.lists.isEmpty) }

    var body: some View {
        VStack(spacing: 0) {
            Rows {
                header.zIndex(1)
                if folder.isOpen {
                    ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, index: index + 1, count: rowCount).transition(model.flying.contains(item.id) ? .flight(reduceMotion) : unfold(index))
                    }
                    if hasUpcoming {
                        UpcomingFolder(items: section.upcoming, folder: folder, index: section.items.count + 1, count: rowCount).transition(unfold(section.items.count))
                    }
                    addRow.transition(unfold(rowCount - 2))
                }
            }
            .zIndex(1)
            if folder.isOpen {
                ForEach(Array(section.lists.enumerated()), id: \.element.id) { index, list in
                    ListGroup(list: list).padding(.top, 14).transition(unfold(rowCount - 1 + index))
                }
            }
        }
        .padding(.vertical, hasFrame ? FolderFrame.room : 0)
        .background { if hasFrame { FolderFrame().transition(.opacity) } }
        .risesWhenOpened(folder.isOpen)
        .sensoryFeedback(.selection, trigger: folder.isOpen)
    }

    private func unfold(_ index: Int) -> AnyTransition { .unfold(index, reduceMotion: reduceMotion) }

    private var header: some View {
        HStack(spacing: 0) {
            Button { withAnimation(.spring(duration: 0.45, bounce: 0.18)) { model.toggleFolder(folder.id) } } label: {
                HStack(spacing: 14) {
                    Badge(symbol: folder.symbol, scalloped: folder.isOpen, fill: folder.tint.fill, ink: folder.tint.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(folder.name).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                        Text(detail).font(.subheadline).foregroundStyle(section.dueCount > 0 ? Tint.orange.ink : Palette.soft).contentTransition(.numericText())
                    }
                    // Large text takes as many lines as it needs.
                    .fixedSize(horizontal: false, vertical: true)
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
            .asks("Remove “\(folder.name)”?", note: hasReminders ? "Throwing everything away also deletes its reminders from Apple's Reminders app." : nil, when: $confirmsRemove) {
                Button("Keep what's inside") { remove(withContents: false) }
                if !section.isEmpty { Button("Throw everything in the bin", role: .destructive) { remove(withContents: true) } }
            }
        }
        .padding(.leading, 14)
        .padding(.vertical, 9)
        .tile(0, of: folder.isOpen ? rowCount : 1, line: 72)
        .contextMenu { menu }
    }

    private var hasReminders: Bool { (section.items + section.upcoming + section.finished).contains { $0.reminderID != nil } }

    private func remove(withContents: Bool) {
        confirmsRemove = false
        withAnimation(.smooth) { model.removeFolder(folder.id, throwingAwayContents: withContents) }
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
            let now = section.items.isEmpty && section.lists.allSatisfy(\.entries.isEmpty) && section.finished.isEmpty && section.upcomingCount > 0 ? "Nothing today" : "All done"
            // Said once: in an open folder the row for it is right below.
            return section.upcomingCount == 0 || folder.isOpen && hasUpcoming ? now : "\(now), \(section.upcomingCount) upcoming"
        }
        return section.dueCount > 0 ? "\(section.leftCount) left, \(section.dueCount) for today" : "\(section.leftCount) left"
    }
}

/// A fine line around an open folder, a little outside of its cards.
private struct FolderFrame: View {
    static let room = 7.0
    @Environment(\.corners) private var corners

    var body: some View {
        let shape = CornerShape(corners.card().around(Self.room))
        shape
            .fill(Palette.ink.opacity(0.03))
            .overlay { shape.strokeBorder(Palette.ink.opacity(0.11), lineWidth: 1) }
            .padding(.horizontal, -Self.room)
            .accessibilityHidden(true)
    }
}

/// Says which folder something is in, in the colours of that folder. Nobody has to guess where a to-do or an Upcoming belongs.
struct FolderTag: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.colorScheme) private var scheme
    /// The folder it is in.
    let id: UUID?
    /// Lies outside of its folder, and says which one that is even when the tags are switched off.
    var isAway = false

    var body: some View {
        if model.data.showsTag(of: id, isAway: isAway) {
            let folder = model.data.folders.first { $0.id == id }
            HStack(spacing: 4) {
                Image(systemName: folder?.symbol ?? "tray").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                Text(folder?.name ?? String(localized: "No folder")).font(.caption.weight(.semibold)).lineLimit(1)
                    .accessibilityLabel(folder.map { "In \($0.name)" } ?? "In no folder")
            }
            .foregroundStyle(folder?.tint.ink ?? Palette.soft)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            // In the dark it is a glow of its own colour. The usual dark fill would melt into the lighter rows of Upcoming.
            .background(folder.map { scheme == .dark ? $0.tint.ink.opacity(0.17) : $0.tint.fill } ?? Palette.ink.opacity(0.09), in: CornerShape(corners.button(height: 21)))
        }
    }
}

/// Puts a to-do or a list into another folder, right from its menu.
struct MoveMenu: View {
    @Environment(AppModel.self) private var model
    let current: UUID?
    let move: (UUID?) -> Void

    var body: some View {
        let folders = model.data.folders, place = folders.first { $0.id == current }
        if !folders.isEmpty {
            Menu {
                ForEach(folders) { folder in if folder.id != place?.id { Button { move(folder.id) } label: { Label(folder.name, systemImage: folder.symbol) } } }
                if place != nil { Button("No folder", systemImage: "tray") { move(nil) } }
            } label: {
                Label("Move to", systemImage: "folder")
            }
        }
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
