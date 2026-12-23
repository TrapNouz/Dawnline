import SwiftUI
import DawnlineCore

/// A folder as a section: its own row on top, and everything in it unfolding from underneath.
struct FolderGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: FolderSection
    @State private var confirmsRemove = false

    private var folder: TodoFolder { section.folder }
    private var rowCount: Int { section.items.count + 2 }

    var body: some View {
        VStack(spacing: 3) {
            header.zIndex(1)
            if folder.isOpen {
                ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                    TodoRow(item: item, index: index + 1, count: rowCount).transition(unfold(index))
                }
                addRow.transition(unfold(section.items.count))
                ForEach(Array(section.lists.enumerated()), id: \.element.id) { index, list in
                    ListGroup(list: list).padding(.top, 14).transition(unfold(section.items.count + 1 + index))
                }
            }
        }
        .sensoryFeedback(.selection, trigger: folder.isOpen)
        .confirmationDialog("Remove “\(folder.name)”?", isPresented: $confirmsRemove, titleVisibility: .visible) {
            Button("Keep what's inside") { withAnimation(.smooth) { model.removeFolder(folder.id, throwingAwayContents: false) } }
            if !section.isEmpty {
                Button("Throw everything in the bin", role: .destructive) { withAnimation(.smooth) { model.removeFolder(folder.id, throwingAwayContents: true) } }
            }
        } message: {
            if section.items.contains(where: { $0.reminderID != nil }) {
                Text("Throwing everything away also deletes its reminders from Apple's Reminders app.")
            }
        }
    }

    /// Rows come out one after another, from behind the row above.
    private func unfold(_ index: Int) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let place = Double(min(index, 8))
        return .asymmetric(
            insertion: AnyTransition(Unfold(distance: 34 + 8 * place)).animation(.spring(duration: 0.5, bounce: 0.24).delay(0.035 * place)),
            removal: AnyTransition(Unfold(distance: 26 + 6 * place)).animation(.smooth(duration: 0.26))
        )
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
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(folder.name)
            .accessibilityValue("\(detail), \(folder.isOpen ? "open" : "closed")")
            .accessibilityHint(folder.isOpen ? "Closes the folder" : "Opens the folder")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("folder \(folder.name)")
            Menu { menu } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Palette.quietInk).frame(width: 48, height: 52).contentShape(.rect)
            }
            .accessibilityLabel("Options for \(folder.name)")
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
        .buttonStyle(.plain)
        .tile(rowCount - 1, of: rowCount)
    }

    private var detail: String {
        if section.isEmpty { return "Empty" }
        if section.leftCount == 0 { return "All done" }
        return section.dueCount > 0 ? "\(section.leftCount) left, \(section.dueCount) for today" : "\(section.leftCount) left"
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
