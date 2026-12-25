import SwiftUI
import DawnlineCore

/// A folder as one card: its own row on top, and everything in it below, sorted under small titles.
struct FolderGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.corners) private var corners
    @Environment(\.cardGround) private var ground
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: FolderSection
    @State private var confirmsRemove = false

    private var folder: TodoFolder { section.folder }
    private var hasUpcoming: Bool { !section.upcoming.isEmpty && model.data.todoView.upcomingIsInFolders }

    var body: some View {
        // How many rows are above each part. They come out one after another.
        let lists = section.items.isEmpty ? 0 : section.items.count + 1, end = lists + (section.lists.isEmpty ? 0 : section.lists.count + 1)
        VStack(spacing: 0) {
            header.zIndex(1)
            if folder.isOpen {
                if !section.items.isEmpty {
                    PartTitle(part: .today, count: section.items.count { !$0.isDone }, isInside: true).transition(unfold(0))
                    ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, index: index, count: section.items.count, isInside: true)
                            .padding(.horizontal, 6)
                            .transition(model.flying.contains(item.id) ? .flight(reduceMotion) : unfold(index + 1))
                    }
                }
                if !section.lists.isEmpty {
                    PartTitle(part: .lists, count: section.lists.count, isInside: true).transition(unfold(lists))
                    ForEach(Array(section.lists.enumerated()), id: \.element.id) { index, list in
                        ListGroup(list: list, isInside: true).transition(unfold(lists + 1 + index))
                    }
                }
                if hasUpcoming { UpcomingSection(items: section.upcoming, folder: folder).transition(unfold(end)) }
                addButtons.transition(unfold(end + (hasUpcoming ? 1 : 0)))
            }
        }
        .onOneCard()
        .risesWhenOpened(folder.isOpen)
        .sensoryFeedback(.selection, trigger: folder.isOpen)
    }

    private func unfold(_ index: Int) -> AnyTransition { .unfold(index, reduceMotion: reduceMotion) }

    private var header: some View {
        CardHeader(kind: "folder", name: folder.name, state: detail, badge: Badge(symbol: folder.symbol, scalloped: folder.isOpen, fill: folder.tint.fill, ink: folder.tint.ink),
                   font: .title3.weight(.semibold), isOpen: folder.isOpen) {
            model.toggleFolder(folder.id)
        } detail: {
            Text(detail).font(.subheadline).foregroundStyle(section.dueCount > 0 ? Tint.orange.ink : Palette.soft).contentTransition(.numericText())
        } options: {
            Menu { menu } label: { OptionsDots() }
                .opensPage(folder.id.uuidString, radius: 20)
                .accessibilityLabel("Options for \(folder.name)")
                // Comes from the button that was tapped.
                .asks("Remove “\(folder.name)”?", note: hasReminders ? "Throwing everything away also deletes its reminders from Apple's Reminders app." : nil, when: $confirmsRemove) {
                    Button("Keep what's inside") { remove(withContents: false) }
                    if !section.isEmpty { Button("Throw everything in the bin", role: .destructive) { remove(withContents: true) } }
                }
        }
        .padding(.vertical, 9)
        .background {
            // What is in the folder comes out from behind this. Open, it has a glow in the colour of the folder.
            Palette.card(Palette.tile, on: ground)
            LinearGradient(colors: [folder.tint.ink.opacity(0.1), folder.tint.ink.opacity(0)], startPoint: .top, endPoint: .bottom).opacity(folder.isOpen ? 1 : 0)
        }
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

    /// Each says what it adds.
    private var addButtons: some View {
        let task = add("Task", label: "Add a task to \(folder.name)", page: "newTodo \(folder.id)") { model.sheet = .newTodo(folder: folder.id) }
        let list = add("List", label: "Add a list to \(folder.name)", page: "newList \(folder.id)") { model.sheet = .newList(folder: folder.id) }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 9) { task; list }
            VStack(alignment: .leading, spacing: 3) { task; list }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, section.isEmpty ? 0 : 7)
        .padding(.bottom, 12)
    }

    private func add(_ title: LocalizedStringKey, label: String, page: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.footnote.weight(.bold))
                Text(title).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Palette.tick)
            .padding(.leading, 13)
            .padding(.trailing, 16)
            .frame(minHeight: 38)
            .background(Palette.card(Palette.quiet, on: ground), in: CornerShape(corners.button(height: 38)))
            .opensPage(page, radius: CGFloat(corners.button(height: 38).radiusBehind), fill: Palette.quiet)
            // As high as a finger needs.
            .padding(.vertical, 3)
            .contentShape(.rect)
        }
        .buttonStyle(.press(0.95))
        .accessibilityLabel(label)
    }

    private var detail: String {
        if section.isEmpty { return "Empty" }
        if section.leftCount == 0 {
            let isUntouched = section.items.isEmpty && section.lists.allSatisfy(\.entries.isEmpty) && section.finished.isEmpty
            if isUntouched, section.upcomingCount == 0, !section.lists.isEmpty { return section.lists.count == 1 ? "1 empty list" : "\(section.lists.count) empty lists" }
            let now = isUntouched && section.upcomingCount > 0 ? "Nothing today" : "All done"
            // Said once: in an open folder the title for it is right below.
            return section.upcomingCount == 0 || folder.isOpen && hasUpcoming ? now : "\(now), \(section.upcomingCount) upcoming"
        }
        return section.dueCount > 0 ? "\(section.leftCount) left, \(section.dueCount) for today" : "\(section.leftCount) left"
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
