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
    let name: String
    @Binding var icon: AutoIcon
    @State private var showsAll = false

    private var choices: [String] {
        var seen = Set<String>()
        return (IconCatalog.suggestions(for: name, limit: 8) + [icon.symbol] + Icons.popular).filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroller in
                ScrollView(.horizontal) {
                    LazyHGrid(rows: [GridItem(.fixed(50), spacing: 6), GridItem(.fixed(50))], spacing: 6) {
                        ForEach(choices, id: \.self) { symbol in IconButton(symbol: symbol, isChosen: symbol == icon.symbol) { icon.pick(symbol) } }
                    }
                    .padding(.horizontal, 12)
                }
                .scrollIndicators(.hidden)
                .frame(height: 106)
                .padding(.vertical, 10)
                .animation(.smooth(duration: 0.3), value: choices)
                .onChange(of: name) { if let first = choices.first { scroller.scrollTo(first, anchor: .leading) } }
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
            .buttonStyle(.plain)
            .accessibilityIdentifier("allIcons")
        }
        .background(Palette.tile, in: .rect(cornerRadius: 26))
        .clipShape(.rect(cornerRadius: 26))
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
            Badge(symbol: symbol, size: 50, scalloped: isChosen, fill: isChosen ? Palette.ink : .clear, ink: isChosen ? Palette.onInk : Palette.quietInk)
        }
        .buttonStyle(.plain)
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
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        if query.trimmingCharacters(in: .whitespaces).isEmpty {
                            ForEach(IconCatalog.categories) { section in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(section.name).sectionTitle().padding(.horizontal, 16)
                                    grid(section.icons)
                                }
                                .id(section.name)
                            }
                        } else {
                            let found = IconCatalog.search(query)
                            if found.isEmpty { ContentUnavailableView.search(text: query).padding(.top, 40) } else { grid(found) }
                        }
                    }
                    .padding(16)
                }
                .onAppear {
                    if let section = IconCatalog.categories.first(where: { $0.icons.contains { $0.symbol == chosen } }) { scroller.scrollTo(section.name, anchor: .top) }
                }
            }
            .background(Palette.page)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
            .autocorrectionDisabled()
            .navigationTitle("Icons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() }.tint(Palette.ink) } }
        }
    }

    private func grid(_ icons: [CatalogIcon]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 6)], spacing: 6) {
            ForEach(icons) { icon in
                IconButton(symbol: icon.symbol, isChosen: icon.symbol == chosen) {
                    pick(icon.symbol)
                    dismiss()
                }
            }
        }
        .padding(10)
        .tile()
    }
}
