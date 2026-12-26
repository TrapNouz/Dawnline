import SwiftUI
import DawnlineCore

/// A list with its items. Everything about it has corners, while a task is round.
struct ListGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.cardGround) private var ground
    @Environment(\.rowSpace) private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let list: TodoList
    /// On the card of its folder, instead of on one of its own.
    var isInside = false
    /// Once all of it is ticked, it goes down into the light in one piece.
    var flies = false
    /// It lies in the light, where nothing is added to it.
    var isFinished = false

    var body: some View {
        if isInside { parts } else { parts.onOneCard().flies(list.id, in: flies ? space : nil) }
    }

    private var parts: some View {
        VStack(spacing: 0) {
            header.zIndex(1)
            if list.isOpen {
                ForEach(Array(list.entries.enumerated()), id: \.element.id) { index, entry in
                    // One that is done with leaves on its own, and does not go back up.
                    row(entry).transition(entry.isDone && list.removesDone ? .settle(reduceMotion) : unfold(index))
                }
                if !isFinished { addRow.transition(unfold(list.entries.count)) }
            }
        }
        .padding(.bottom, list.isOpen ? 7 : 0)
        .risesWhenOpened(list.isOpen)
        .sensoryFeedback(.selection, trigger: list.isOpen)
    }

    private func unfold(_ index: Int) -> AnyTransition { .unfold(index, reduceMotion: reduceMotion) }

    private var header: some View {
        CardHeader(kind: "list", name: list.name, state: list.entries.isEmpty ? amount : "List, \(amount.lowercased())",
                   badge: Badge(symbol: list.symbol, size: isInside ? 40 : 44, isSquare: true, fill: list.tint.fill, ink: list.tint.ink),
                   font: isInside ? .body.weight(.semibold) : .title3.weight(.semibold), isOpen: list.isOpen) {
            model.toggleList(list.id)
        } detail: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { tag; howMuch }
                VStack(alignment: .leading, spacing: 4) { tag; howMuch }
            }
        } options: {
            Menu { menu } label: { OptionsDots() }.accessibilityLabel("Options for \(list.name)")
        }
        .padding(.vertical, isInside ? 5 : 9)
        .background(Palette.card(Palette.tile, on: ground))
        .contextMenu { menu }
        .opensPage(list.id.uuidString, radius: 16)
        .tracksPlace(of: list.id, in: model.trash)
    }

    private var tag: some View { FolderTag(id: list.folderID, isAway: flies) }
    private var howMuch: some View { Text(amount).font(.subheadline).foregroundStyle(Palette.soft).contentTransition(.numericText()) }

    private var amount: String {
        let left = list.entries.count - list.doneCount
        if list.entries.isEmpty { return "Empty list" }
        if left == 0 { return "All done" }
        return list.removesDone ? "\(left) left" : "\(list.doneCount) of \(list.entries.count) done"
    }

    @ViewBuilder private var menu: some View {
        Button("Edit list", systemImage: "pencil") { model.sheet = .editList(list) }
        MoveMenu(current: list.folderID) { model.move(list.id, to: $0) }
        Button("Delete list", systemImage: "trash", role: .destructive) { model.throwAway(list.id) }
    }

    private func row(_ entry: ListEntry) -> some View {
        Button { withAnimation(.smooth(duration: 0.3)) { model.toggle(entry, in: list) } } label: {
            line(BoxTick(on: entry.isDone, tint: list.tint), PennedName(name: entry.title, isDone: entry.isDone).opacity(entry.isDone && !Appearance.shared.isInk ? 0.65 : 1))
        }
        .buttonStyle(.press(0.98))
        .accessibilityAddTraits(entry.isDone ? .isSelected : [])
    }

    private var addRow: some View {
        Button { model.sheet = .editList(list, adds: true) } label: {
            line(NewBox(), Text("Add an item").foregroundStyle(Palette.soft))
        }
        .buttonStyle(.press(0.98))
        .accessibilityLabel("Add an item to \(list.name)")
    }

    /// The boxes are below the icon of the list, and the words below its name.
    private func line(_ box: some View, _ text: some View) -> some View {
        HStack(spacing: 0) {
            box.frame(width: 72)
            text.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 16)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

/// Where the next item goes.
private struct NewBox: View {
    @Environment(\.corners) private var corners

    var body: some View {
        CornerShape(corners.box(24))
            .strokeBorder(Palette.quietInk.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [3.2, 2.6]))
            .overlay { Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.quietInk) }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}
