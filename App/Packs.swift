import SwiftUI
import UniformTypeIdentifiers
import DawnlineCore

extension UTType {
    /// Declared in Support/Info.plist, so iOS opens these files with Dawnline.
    static let dawnlinePack = UTType(exportedAs: "app.dawnline.pack")
}

/// A pack on its way to someone else.
struct PackFile: Transferable {
    let pack: Pack

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .dawnlinePack) { SentTransferredFile(try $0.write()) }
            .suggestedFileName { $0.pack.fileName }
    }

    /// iOS clears this folder by itself.
    func write() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Packs"), file = folder.appending(path: pack.fileName)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try pack.fileData().write(to: file, options: .atomic)
        return file
    }

    static func read(_ url: URL) async -> Result<Pack, Pack.Problem> {
        await Task.detached(priority: .userInitiated) {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            var result: Result<Pack, Pack.Problem> = .failure(.unreadable)
            // Coordinated, so a file that is still in iCloud is fetched first.
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { file in
                // Asked first: a file of any size can carry the name of a pack.
                guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return }
                guard size <= Pack.maxBytes else { return result = .failure(.tooLarge) }
                guard let data = try? Data(contentsOf: file) else { return }
                do throws(Pack.Problem) { result = .success(try Pack(fileData: data)) } catch { result = .failure(error) }
            }
            // iOS puts a copy of an opened file here, and never removes it.
            let inbox = URL.documentsDirectory.appending(path: "Inbox").resolvingSymlinksInPath()
            if url.resolvingSymlinksInPath().deletingLastPathComponent().pathComponents == inbox.pathComponents { try? FileManager.default.removeItem(at: url) }
            return result
        }.value
    }
}

/// A file someone opened, with the pack in it or the reason there is none.
struct OpenedPack: Identifiable {
    let id = UUID()
    let result: Result<Pack, Pack.Problem>
}

extension Pack.Problem {
    var text: LocalizedStringKey {
        switch self {
        case .notAPack: "This file is not a Dawnline pack, or it is damaged."
        case .tooLarge: "This file is larger than a pack can be."
        case .newer: "This pack was made with a newer version of Dawnline. Update the app to open it."
        case .empty: "There are no tasks in this pack."
        case .unreadable: "The file could not be read. If it is in iCloud, check your connection and try again."
        }
    }
}

// MARK: Your own packs

/// The packs made here, and the way to open one from someone else. Reached from Settings.
struct PackList: View {
    @Environment(AppModel.self) private var model
    @State private var isMaking = false
    @State private var isChoosing = false
    @State private var shown: UUID?

    var body: some View {
        PlainList {
            Section {
                ForEach(model.data.packs) { own in
                    Button { shown = own.id } label: { row(own) }
                }
                .onDelete { offsets in model.change { $0.packs.remove(atOffsets: offsets) } }
                Button("Make a pack", systemImage: "plus") { isMaking = true }
                    .disabled(model.data.tasks.isEmpty)
                    .accessibilityIdentifier("makePack")
            } header: {
                Text("Your packs")
            } footer: {
                Text(model.data.tasks.isEmpty ? "Add tasks to your routine first. Then you can put them in a pack." : "A pack is a file with your routines, to send to someone else. It holds the tasks, not what you did or when.")
            }
            Section {
                Button("Open a pack", systemImage: "folder") { isChoosing = true }.accessibilityIdentifier("openPack")
            } footer: {
                Text("You see what's in a pack before anything is added. Tapping one in Messages, Mail or Files works too.")
            }
        }
        .navigationTitle("Packs")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $shown) { OwnPackPage(id: $0) }
        .sheet(isPresented: $isMaking) { PackEditor(pack: nil) { shown = $0 } }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.dawnlinePack]) { result in
            guard case .success(let file) = result else { return }
            Task {
                // The file browser has to be gone before the next sheet can show.
                try? await Task.sleep(for: .seconds(0.5))
                model.openPack(file)
            }
        }
    }

    private func row(_ own: OwnPack) -> some View {
        HStack(spacing: 14) {
            Badge(symbol: own.symbol, scalloped: true, fill: own.tint.fill, ink: own.tint.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text(own.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text(model.data.pack(own).map { summary($0.routines) } ?? "Nothing in it").font(.subheadline).foregroundStyle(Palette.soft)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.quietInk).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

private func summary(_ routines: [Pack.Routine]) -> String {
    let tasks = routines.reduce(0) { $0 + $1.tasks.count }, taskText = tasks == 1 ? "1 task" : "\(tasks) tasks"
    guard let first = routines.first, routines.count == 1 else { return "\(routines.count) routines, \(taskText)" }
    return "\(taskText), \(first.minutes) min"
}

/// One of your packs, as the person you send it to will see it.
struct OwnPackPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var editing: OwnPack?

    var body: some View {
        let own = model.data.packs.first { $0.id == id }
        let pack = own.flatMap { model.data.pack($0) }
        Group {
            if let pack {
                ScrollView {
                    VStack(spacing: 24) {
                        PackHeader(pack: pack)
                        PackRoutines(routines: pack.routines, chosen: nil)
                    }
                    .padding(16)
                }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 8) {
                        ShareLink(item: PackFile(pack: pack), preview: SharePreview(pack.name, icon: Image(AppIcon.dawn.preview))) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(MorphButtonStyle())
                        .accessibilityIdentifier("sharePack")
                        Text("Always sent with your tasks as they are now.").font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            } else {
                ContentUnavailableView("Nothing to share", systemImage: Pack.symbol, description: Text("The routines in this pack are empty or were deleted. Tap Edit to choose others."))
            }
        }
        .dawnPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Edit") { editing = own }.accessibilityIdentifier("editPack") } }
        .sheet(item: $editing) { PackEditor(pack: $0) { _ in } }
        // Deleted in the editor.
        .onChange(of: own == nil) { _, isGone in if isGone { dismiss() } }
    }
}

/// Makes a pack or changes one.
struct PackEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private let original: OwnPack?
    private let saved: (UUID) -> Void
    @State private var name: String
    @State private var about: String
    @State private var author: String
    @State private var icon: AutoIcon
    @State private var tint: Tint
    @State private var chosen: Set<UUID>
    @State private var includesTimes: Bool
    @State private var confirmsDelete = false

    init(pack: OwnPack?, saved: @escaping (UUID) -> Void) {
        original = pack
        self.saved = saved
        _name = State(initialValue: pack?.name ?? "")
        _about = State(initialValue: pack?.about ?? "")
        _author = State(initialValue: pack?.author ?? "")
        _icon = State(initialValue: AutoIcon(symbol: pack?.symbol, name: pack?.name ?? "", fallback: Pack.symbol))
        _tint = State(initialValue: pack?.tint ?? .orange)
        _chosen = State(initialValue: Set(pack?.profiles ?? []))
        _includesTimes = State(initialValue: pack?.includesTimes ?? false)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// A routine without tasks has nothing to send.
    private var choices: [DayRoutine] { model.data.allRoutines.filter { !model.data.tasks(in: $0.id).isEmpty } }
    /// With one routine there is nothing to choose.
    private var picked: [DayRoutine] { choices.count == 1 ? choices : choices.filter { chosen.contains($0.id) } }
    private var haveTimes: Bool { picked.contains { let times = model.data.timesToShare(of: $0); return !times.weekdays.isEmpty || times.start != nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    EditorHeader(symbol: icon.symbol, tint: tint, prompt: "Pack name", name: $name)
                    IconPicker(name: name, icon: $icon)
                    TintPicker(tint: $tint)
                    words
                    if choices.count > 1 { routines }
                    if haveTimes { times.transition(.settle(reduceMotion)) }
                    if let original { deleteButton(original) }
                }
                .padding(16)
                .animation(.smooth(duration: 0.3), value: haveTimes)
            }
            .editorPage(title: original == nil ? "New pack" : "Edit pack", top: Palette.dawnTop, canSave: !trimmed.isEmpty && !picked.isEmpty, save: save)
        }
        .onChange(of: name) { icon.update(name: name, fallback: Pack.symbol) }
        .onAppear { if original == nil, chosen.isEmpty, !model.data.tasks(in: model.todaysRoutine.id).isEmpty { chosen = [model.todaysRoutine.id] } }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rows {
                TextField("What is it for?", text: $about, axis: .vertical)
                    .lineLimit(1...5)
                    .accessibilityIdentifier("packAbout")
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .tile(0, of: 2)
                TextField("Made by", text: $author)
                    .accessibilityIdentifier("packAuthor")
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .tile(1, of: 2)
            }
            .foregroundStyle(Palette.ink)
            Text("Both are optional. Whoever gets the pack can read them.").font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18)
        }
    }

    private var routines: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Routines in this pack").sectionTitle().padding(.horizontal, 4)
            Rows {
                ForEach(Array(choices.enumerated()), id: \.element.id) { index, routine in
                    let on = chosen.contains(routine.id)
                    Button { if on { chosen.remove(routine.id) } else { chosen.insert(routine.id) } } label: {
                        HStack(spacing: 14) {
                            Badge(symbol: model.data.symbolToShare(of: routine), fill: Tint.orange.fill, ink: Tint.orange.ink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.data.fullName(of: routine)).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                                Text(model.summary(of: routine.id)).font(.subheadline).foregroundStyle(Palette.soft)
                            }
                            Spacer(minLength: 8)
                            TickMark(on: on)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.press(0.98))
                    .tile(index, of: choices.count, line: 72)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: chosen)
        }
    }

    private var times: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Include days and start times", isOn: $includesTimes).linesSwitches()
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 18)
                .frame(minHeight: 56)
                .tile()
                .accessibilityIdentifier("includesTimes")
            Text("Whoever gets the pack chooses whether to use them.").font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18)
        }
    }

    private func deleteButton(_ own: OwnPack) -> some View {
        Button("Delete pack", role: .destructive) { confirmsDelete = true }
            .frame(maxWidth: .infinity, minHeight: 54)
            .tint(.red)
            .tile()
            .confirmationDialog("Delete \(own.name)? Your routines stay, and so do packs you already sent.", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    withAnimation(Motion.behindSheet) { model.change { $0.packs.removeAll { $0.id == own.id } } }
                    dismiss()
                }
            }
    }

    private func save() {
        let own = OwnPack(id: original?.id ?? UUID(), name: trimmed, about: about.trimmingCharacters(in: .whitespacesAndNewlines),
                          author: author.trimmingCharacters(in: .whitespacesAndNewlines), symbol: icon.symbol, tint: tint,
                          profiles: picked.map(\.id), includesTimes: includesTimes && haveTimes)
        withAnimation(Motion.behindSheet) { model.change { $0.save(own) } }
        dismiss()
        saved(own.id)
    }
}

// MARK: What a pack holds

struct PackHeader: View {
    let pack: Pack

    var body: some View {
        VStack(spacing: 10) {
            Badge(symbol: pack.symbol, size: 108, scalloped: true, fill: pack.tint.fill, ink: pack.tint.ink)
            Text(pack.name).font(.title.weight(.semibold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if !pack.about.isEmpty { Text(pack.about).foregroundStyle(Palette.ink) }
            if !pack.author.isEmpty { Text("Made by \(pack.author)").font(.subheadline).foregroundStyle(Palette.soft) }
        }
        .multilineTextAlignment(.center)
    }
}

/// One routine shows its tasks. Several fold open, so a large pack stays short.
struct PackRoutines: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let routines: [Pack.Routine]
    /// Which ones to add. Nil when there is nothing to choose.
    let chosen: Binding<Set<Int>>?
    @State private var open: Set<Int> = []

    var body: some View {
        if let only = routines.first, routines.count == 1 {
            VStack(alignment: .leading, spacing: 10) {
                Rows { tasks(of: only) }
                Text("\(only.minutes) min in all").font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18)
            }
        } else {
            VStack(spacing: 12) {
                ForEach(Array(routines.enumerated()), id: \.offset) { index, routine in
                    let isOpen = open.contains(index)
                    Rows {
                        header(routine, index: index, isOpen: isOpen).tile(0, of: isOpen ? routine.tasks.count + 1 : 1, line: 72).zIndex(1)
                        if isOpen { tasks(of: routine, after: 1) }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: chosen?.wrappedValue)
        }
    }

    private func header(_ routine: Pack.Routine, index: Int, isOpen: Bool) -> some View {
        HStack(spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.3)) { if isOpen { open.remove(index) } else { open.insert(index) } } } label: {
                HStack(spacing: 14) {
                    Badge(symbol: routine.symbol, scalloped: isOpen, fill: Tint.orange.fill, ink: Tint.orange.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(routine.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Palette.quietInk)
                                .rotationEffect(.degrees(isOpen ? 180 : 0)).accessibilityHidden(true)
                        }
                        Text(summary([routine])).font(.subheadline).foregroundStyle(Palette.soft)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .padding(.vertical, 11)
                .contentShape(.rect)
            }
            .buttonStyle(.press(0.98))
            .accessibilityElement(children: .combine)
            .accessibilityHint(isOpen ? "Hides the tasks" : "Shows the tasks")
            if let chosen {
                let on = chosen.wrappedValue.contains(index)
                Button { if on { chosen.wrappedValue.remove(index) } else { chosen.wrappedValue.insert(index) } } label: {
                    TickMark(on: on).padding(.horizontal, 14).frame(minHeight: 66).contentShape(.rect)
                }
                .buttonStyle(.press(0.85))
                .accessibilityLabel("Add \(routine.name)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func tasks(of routine: Pack.Routine, after offset: Int = 0) -> some View {
        ForEach(Array(routine.tasks.enumerated()), id: \.offset) { index, task in
            TaskPreview(name: task.name, symbol: task.symbol, length: task.length, isWater: task.kind != .timed, detail: detail(task))
                .tile(index + offset, of: routine.tasks.count + offset, line: 72)
                .transition(.unfold(index, reduceMotion: reduceMotion))
        }
    }

    private func detail(_ task: RoutineTask) -> String? {
        var parts: [String] = []
        if case .water(let bottleML, let goal) = task.kind { parts.append("\(goal) × \(bottleML) ml a day") }
        if task.weekdays != RoutineTask.everyDay { parts.append(model.dayNames(task.weekdays)) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

// MARK: A pack from someone else

/// Shows what is in it first. Nothing changes until the button is tapped.
struct OpenedPackSheet: View {
    @Environment(\.dismiss) private var dismiss
    let opened: OpenedPack

    var body: some View {
        NavigationStack {
            Group {
                switch opened.result {
                case .success(let pack): AddPackPage(pack: pack)
                case .failure(let problem): ContentUnavailableView("This pack can't be opened", systemImage: Pack.symbol, description: Text(problem.text)).dawnPage()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Palette.ink) } }
        }
    }
}

private struct AddPackPage: View {
    private enum Target: Hashable { case newRoutine, newProfile, routine(UUID) }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pack: Pack
    @State private var chosen: Set<Int> = []
    @State private var target = Target.newRoutine
    @State private var replaces = false
    @State private var usesTimes = false
    @State private var confirmsReplace = false

    private var picked: [Pack.Routine] { pack.routines.indices.filter(chosen.contains).map { pack.routines[$0] } }
    /// Several routines in one would make a very long morning, so each one stays on its own.
    private var place: Target { if picked.count > 1, case .routine = target { .newRoutine } else { target } }
    private var old: UUID? { if case .routine(let id) = place { id } else { nil } }
    private var isTaken: Bool { old.map { !model.data.tasks(in: $0).isEmpty } ?? false }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                PackHeader(pack: pack)
                PackRoutines(routines: pack.routines, chosen: $chosen)
                if !picked.isEmpty { options.transition(.settle(reduceMotion)) }
            }
            .padding(16)
        }
        .dawnPage()
        .safeAreaInset(edge: .bottom) {
            Button(title) { if isTaken && replaces { confirmsReplace = true } else { add() } }
                .buttonStyle(MorphButtonStyle())
                .disabled(picked.isEmpty)
                .opacity(picked.isEmpty ? 0.4 : 1)
                .accessibilityIdentifier("addPack")
                .confirmationDialog("Replace \(taskCount) in \(name(of: old)) with this routine?", isPresented: $confirmsReplace, titleVisibility: .visible) {
                    Button("Replace", role: .destructive, action: add)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(.bar)
        }
        .onAppear {
            guard chosen.isEmpty else { return }
            chosen = Set(pack.routines.indices)
            // An empty routine is the obvious place. Anything else stays as it is, unless asked.
            if !model.data.usesProfiles, model.data.tasks.isEmpty { target = .routine(RoutineProfile.mainID) }
            // For other days, such as one for work and one for the weekend.
            else if pack.routines.count > 1, pack.routines.allSatisfy({ !$0.weekdays.isEmpty }), Set(pack.routines.map(\.weekdays)).count > 1 { target = .newProfile }
        }
        .animation(.smooth(duration: 0.3), value: chosen)
        .animation(.smooth(duration: 0.3), value: target)
        .animation(.smooth(duration: 0.3), value: usesTimes)
    }

    private var taskCount: String {
        let count = old.map { model.data.tasks(in: $0).count } ?? 0
        return count == 1 ? "the task" : "the \(count) tasks"
    }

    private func name(of id: UUID?) -> String {
        guard let id, model.data.allRoutines.count > 1 else { return "my routine" }
        return model.data.fullName(of: model.data.routine(id))
    }

    private var title: String {
        switch place {
        case .newRoutine: picked.count > 1 ? "Add \(picked.count) routines" : "Add as a new routine"
        case .newProfile: picked.count > 1 ? "Add \(picked.count) profiles" : "Add as a new profile"
        case .routine(let id): isTaken && replaces ? "Replace \(name(of: id))" : "Add to \(name(of: id))"
        }
    }

    private var options: some View {
        let offersTimes = switch place {
        case .newRoutine: picked.contains { $0.start != nil }
        case .newProfile: picked.contains(where: \.suggestsTimes)
        case .routine: false
        }
        let count = 1 + (offersTimes || isTaken ? 1 : 0)
        return VStack(alignment: .leading, spacing: 10) {
            Rows {
                HStack {
                    Text("Add to")
                    Spacer()
                    Picker("Add to", selection: Binding(get: { place }, set: { target = $0 })) {
                        Text(picked.count > 1 ? "New routines" : "A new routine").tag(Target.newRoutine)
                        Text(picked.count > 1 ? "New profiles" : "A new profile").tag(Target.newProfile)
                        if picked.count == 1 {
                            ForEach(model.data.allRoutines) { Text(model.data.allRoutines.count > 1 ? model.data.fullName(of: $0) : "My routine").tag(Target.routine($0.id)) }
                        }
                    }
                    .accessibilityIdentifier("packTarget")
                }
                .padding(.leading, 18)
                .padding(.trailing, 8)
                .frame(minHeight: 56)
                .tile(0, of: count)
                .zIndex(1)
                if isTaken {
                    Toggle("Replace what's there", isOn: $replaces).linesSwitches().padding(.horizontal, 18).frame(minHeight: 56).tile(count - 1, of: count).accessibilityIdentifier("replaces").transition(.unfold(0, reduceMotion: reduceMotion))
                } else if offersTimes {
                    Toggle(place == .newProfile ? "Use its days and start time" : "Use its start time", isOn: $usesTimes).linesSwitches().padding(.horizontal, 18).frame(minHeight: 56).tile(count - 1, of: count).accessibilityIdentifier("usesTimes").transition(.unfold(0, reduceMotion: reduceMotion))
                }
            }
            .foregroundStyle(Palette.ink)
            if let note = note(offersTimes) { Text(note).font(.subheadline).foregroundStyle(Palette.soft).padding(.horizontal, 18).contentTransition(.opacity).transition(.settle(reduceMotion)) }
        }
    }

    private func note(_ offersTimes: Bool) -> String? {
        var lines: [String] = []
        switch place {
        case .newRoutine: lines.append(picked.count > 1 ? "They become routines of your day, each with its own tasks." : "It becomes another routine of your day, with its own tasks.")
        case .newProfile: if picked.count > 1 { lines.append("Each routine becomes a profile, for days of its own.") }
        case .routine: break
        }
        if offersTimes {
            for routine in picked where place == .newProfile ? routine.suggestsTimes : routine.start != nil {
                let when = [routine.weekdays.isEmpty || place == .newRoutine ? nil : model.dayNames(routine.weekdays), routine.start.map(model.timeText)].compactMap(\.self).joined(separator: ", ")
                lines.append(picked.count > 1 ? "\(routine.name): \(when)." : "\(when).")
            }
            if usesTimes, place == .newProfile, picked.contains(where: { !$0.weekdays.isDisjoint(with: model.data.allProfiles.reduce(into: Set<Int>()) { $0.formUnion($1.weekdays) }) }) {
                lines.append("Days that another profile already has stay with that profile.")
            }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private func add() {
        let new: PackTarget = switch place {
        case .newRoutine: .newRoutines(in: model.todaysProfile.id, withTimes: usesTimes)
        case .newProfile: .newProfiles(withTimes: usesTimes)
        case .routine(let id): .tasks(of: id, replacing: isTaken && replaces)
        }
        model.add(pack, routines: chosen, to: new)
    }
}
