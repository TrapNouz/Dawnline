import SwiftUI
import DawnlineCore

/// The icon of something with a name. It follows the words until the person picks one by hand.
struct AutoIcon: Equatable {
    private(set) var symbol: String
    private(set) var followsName: Bool

    init(symbol: String?, name: String, fallback: String) {
        self.symbol = symbol ?? fallback
        followsName = symbol == nil || symbol == fallback || symbol == IconCatalog.match(name)
    }

    mutating func update(name: String, fallback: String) {
        if followsName { symbol = IconCatalog.match(name) ?? fallback }
    }

    mutating func pick(_ symbol: String) {
        self.symbol = symbol
        followsName = false
    }
}

/// Icons that fit the name first, then the popular ones, and a way to all of them.
struct IconPicker: View {
    @Environment(\.corners) private var corners
    let name: String
    @Binding var icon: AutoIcon
    @State private var showsAll = false

    private var choices: [String] {
        var seen = Set<String>()
        return (IconCatalog.suggestions(for: name, limit: 8) + [icon.symbol] + Icons.popular).filter { seen.insert($0).inserted }
    }

    /// The best matches fill the first columns, top to bottom.
    private static func row(_ row: Int, of choices: [String]) -> [String] { stride(from: row, to: choices.count, by: 2).map { choices[$0] } }

    var body: some View {
        // Once: finding them takes a moment, and every icon below asks for them.
        let choices = choices
        VStack(spacing: 0) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    // Not a lazy grid: iOS may fill those in the background while something moves, which Swift stops the app for.
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<2, id: \.self) { row in
                            HStack(spacing: 6) {
                                ForEach(Self.row(row, of: choices), id: \.self) { symbol in
                                    IconButton(symbol: symbol, isChosen: symbol == icon.symbol) { icon.pick(symbol) }
                                }
                            }
                        }
                    }
                }
                // A margin, not padding: scrolling to the first icon then keeps its distance from the edge.
                .contentMargins(.horizontal, 12, for: .scrollContent)
                .scrollIndicators(.hidden)
                .frame(height: 106)
                .padding(.vertical, 10)
                .animation(.smooth(duration: 0.3), value: choices)
                .onChange(of: name) { if let first = choices.first { withAnimation(.smooth(duration: 0.3)) { scroller.scrollTo(first, anchor: .leading) } } }
            }
            Divider().padding(.leading, 18)
            Button { showsAll = true } label: {
                HStack {
                    Text("All \(IconCatalog.all.count) icons").foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 50)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityIdentifier("allIcons")
        }
        .onCard(Palette.tile)
        .clipShape(CornerShape(corners.card()))
        .sensoryFeedback(.selection, trigger: icon.symbol)
        .sheet(isPresented: $showsAll) {
            IconLibrary(chosen: icon.symbol) { icon.pick($0) }.tint(Palette.tick)
        }
    }
}

private struct IconButton: View {
    let symbol: String
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Badge(symbol: symbol, size: 50, scalloped: isChosen, isChosen: isChosen, fill: isChosen ? Palette.ink : .clear, ink: isChosen ? Palette.onInk : Palette.quietInk)
        }
        .buttonStyle(.press(0.85))
        .accessibilityLabel("Icon: \(IconCatalog.label(symbol))")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

struct IconLibrary: View {
    @Environment(\.dismiss) private var dismiss
    let chosen: String
    let pick: (String) -> Void
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                PlainList {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        ForEach(IconCatalog.categories) { section in
                            Section { rows(section.icons) } header: { Text(section.name).sectionTitle().textCase(nil) }.id(section.name)
                        }
                    } else {
                        rows(IconCatalog.search(query))
                    }
                }
                .scrollContentBackground(.hidden)
                .overlay { if !query.isEmpty, IconCatalog.search(query).isEmpty { ContentUnavailableView.search(text: query) } }
                .onAppear {
                    if let section = IconCatalog.categories.first(where: { $0.icons.contains { $0.symbol == chosen } }) {
                        // A little down, so the search field does not cover the section's title.
                        scroller.scrollTo(section.name, anchor: UnitPoint(x: 0.5, y: 0.12))
                    }
                }
            }
            // Behind the keyboard as well.
            .background { Palette.page.ignoresSafeArea() }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
            .autocorrectionDisabled()
            .navigationTitle("Icons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.tint(Palette.ink) } }
        }
    }

    private func rows(_ icons: [CatalogIcon]) -> some View {
        ForEach(Array(stride(from: 0, to: icons.count, by: 6)), id: \.self) { start in
            HStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { column in
                    if let icon = icons.dropFirst(start + column).first {
                        IconButton(symbol: icon.symbol, isChosen: icon.symbol == chosen) {
                            pick(icon.symbol)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6))
            .listRowSeparator(.hidden)
            .listRowBackground(Palette.tile)
        }
    }
}
