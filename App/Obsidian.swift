import SwiftUI
import DawnlineCore

enum VaultError: LocalizedError, Equatable {
    /// Moved, deleted, or iOS took the permission back.
    case lost
    case unreachable
    case notText(String)

    var errorDescription: String? {
        switch self {
        case .lost: "Your vault can't be found any more. Choose it again."
        case .unreachable: "Your vault can't be reached right now. Dawnline keeps trying."
        case .notText(let name): "\(name) is not a text note, so Dawnline left it alone."
        }
    }
}

/// Reads and writes Dawnline's two notes. Any other note in the vault is never opened.
actor VaultFiles {
    enum Choice: Equatable, Sendable {
        case vault(VaultLink)
        /// No sign of Obsidian in the folder. It may still be right.
        case unsure
        /// A folder with more than one vault inside.
        case several
    }

    struct Contents: Sendable {
        var notes: VaultSync.Notes
        /// With the vault's place and name as they are now.
        var link: VaultLink
    }

    // MARK: Choosing

    func examine(_ folder: URL, evenIfUnsure: Bool) throws -> Choice {
        let isScoped = folder.startAccessingSecurityScopedResource()
        defer { if isScoped { folder.stopAccessingSecurityScopedResource() } }
        let files = FileManager.default
        guard let inside = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil), let bookmark = try? folder.bookmarkData() else { throw VaultError.unreachable }
        func isVault(_ url: URL) -> Bool { files.fileExists(atPath: url.appending(path: ".obsidian").path) }

        let name = folder.lastPathComponent
        if isVault(folder) { return .vault(VaultLink(bookmark: bookmark, name: name)) }
        let vaults = inside.filter(isVault)
        if vaults.count > 1 { return .several }
        if let only = vaults.first { return .vault(VaultLink(bookmark: bookmark, name: only.lastPathComponent, subfolder: only.lastPathComponent)) }
        // Dawnline's own folder was picked.
        if name == VaultSync.folder, Self.hasNotes(folder) { return .vault(VaultLink(bookmark: bookmark, name: name, path: "")) }
        return evenIfUnsure ? .vault(VaultLink(bookmark: bookmark, name: name)) : .unsure
    }

    // MARK: Reading

    func read(_ link: VaultLink) async throws -> Contents {
        var link = link
        let place = try Place(&link)
        defer { place.close() }
        var folder = place.vault.appending(path: link.path)
        if !link.path.isEmpty, !Self.hasNotes(folder), link.lastTasks != nil, let path = Self.findMovedFolder(in: place.vault) {
            link.path = path
            folder = place.vault.appending(path: path)
        }
        let tasks = folder.appending(path: VaultSync.tasksNote), routine = folder.appending(path: VaultSync.routineNote)
        let present = [tasks, routine].filter(Self.exists)
        guard !present.isEmpty else { return Contents(notes: .init(), link: link) }
        let notes = try await Self.coordinate(present.map { .readingIntent(with: $0) }) {
            var notes = VaultSync.Notes(tasks: try Self.text(of: tasks), routine: try Self.text(of: routine))
            notes.otherTasks = Self.otherVersions(of: tasks)
            notes.otherRoutines = Self.otherVersions(of: routine)
            return notes
        }
        return Contents(notes: notes, link: link)
    }

    // MARK: Writing

    /// False when a note was changed after it was read. Nothing is written then.
    func write(_ new: VaultSync.Notes, replacing old: VaultSync.Notes, in link: VaultLink) async throws -> Bool {
        var link = link
        let place = try Place(&link)
        defer { place.close() }
        let folder = place.vault.appending(path: link.path)
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { throw VaultError.unreachable }
        let tasks = folder.appending(path: VaultSync.tasksNote), routine = folder.appending(path: VaultSync.routineNote)
        return try await Self.coordinate([.writingIntent(with: tasks, options: .forMerging), .writingIntent(with: routine, options: .forMerging)]) {
            guard try Self.text(of: tasks) == old.tasks, try Self.text(of: routine) == old.routine else { return false }
            do {
                // Replaced in one go, so a note is never half written.
                if let text = new.tasks, text != old.tasks { try Data(text.utf8).write(to: tasks, options: .atomic) }
                if let text = new.routine, text != old.routine { try Data(text.utf8).write(to: routine, options: .atomic) }
            } catch { throw VaultError.unreachable }
            for (note, merged) in [(tasks, old.otherTasks), (routine, old.otherRoutines)] where !merged.isEmpty {
                for version in NSFileVersion.unresolvedConflictVersionsOfItem(at: note) ?? [] {
                    if let text = try? Self.text(of: version.url), merged.contains(text) { version.isResolved = true }
                }
            }
            return true
        }
    }

    // MARK: Files

    /// The vault while it is open.
    private struct Place {
        let picked: URL
        let vault: URL
        private let isScoped: Bool

        init(_ link: inout VaultLink) throws {
            var isStale = false
            guard let picked = try? URL(resolvingBookmarkData: link.bookmark, bookmarkDataIsStale: &isStale) else { throw VaultError.lost }
            let isScoped = picked.startAccessingSecurityScopedResource()
            let vault = link.subfolder.isEmpty ? picked : picked.appending(path: link.subfolder)
            // Never writes into a vault that was thrown away.
            guard !vault.pathComponents.contains(".Trash"), (try? FileManager.default.contentsOfDirectory(atPath: vault.path)) != nil else {
                if isScoped { picked.stopAccessingSecurityScopedResource() }
                throw VaultError.lost
            }
            if isStale, let fresh = try? picked.bookmarkData() { link.bookmark = fresh }
            link.name = vault.lastPathComponent
            (self.picked, self.vault, self.isScoped) = (picked, vault, isScoped)
        }

        func close() { if isScoped { picked.stopAccessingSecurityScopedResource() } }
    }

    /// iCloud may keep only a stand-in on the phone. Reading the note fetches it.
    private static func exists(_ file: URL) -> Bool {
        let standIn = file.deletingLastPathComponent().appending(path: ".\(file.lastPathComponent).icloud")
        return FileManager.default.fileExists(atPath: file.path) || FileManager.default.fileExists(atPath: standIn.path)
    }

    private static func hasNotes(_ folder: URL) -> Bool {
        exists(folder.appending(path: VaultSync.tasksNote)) || exists(folder.appending(path: VaultSync.routineNote))
    }

    /// Someone may tidy up and move the Dawnline folder into another one.
    private static func findMovedFolder(in vault: URL) -> String? {
        guard let all = FileManager.default.enumerator(at: vault, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .producesRelativePathURLs]) else { return nil }
        for case let url as URL in all where url.lastPathComponent == VaultSync.folder && hasNotes(url) { return url.relativePath }
        return nil
    }

    /// Nil only when there is no such note. One that can't be read is an error, or it would be written over.
    private static func text(of file: URL) throws -> String? {
        guard exists(file) else { return nil }
        let data: Data
        do { data = try Data(contentsOf: file) } catch { throw VaultError.unreachable }
        guard let text = String(data: data, encoding: .utf8) else { throw VaultError.notText(file.lastPathComponent) }
        return text
    }

    private static func otherVersions(of note: URL) -> [String] {
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: note) ?? []).compactMap { try? text(of: $0.url) }
    }

    /// Takes turns with Obsidian and iCloud, and gives up when they take too long.
    private static func coordinate<Value: Sendable>(_ files: [NSFileAccessIntent], _ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let limit = Task {
            try await Task.sleep(for: .seconds(20))
            coordinator.cancel()
        }
        defer { limit.cancel() }
        return try await withCheckedThrowingContinuation { answer in
            coordinator.coordinate(with: files, queue: OperationQueue()) { @Sendable error in
                answer.resume(with: Result {
                    if error != nil { throw VaultError.unreachable }
                    return try work()
                })
            }
        }
    }
}

// MARK: Settings

struct ObsidianPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var isChoosing = false
    @State private var unsure: URL?
    @State private var isDisconnecting = false

    var body: some View {
        PlainForm {
            if let link = model.data.vault { connected(link) } else { start }
        }
        .animation(.smooth, value: model.data.vault?.id)
        .animation(.smooth, value: model.vaultProblem)
        .navigationTitle("Obsidian")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { connect(folder) }
        }
        .alert("Is this your vault?", isPresented: Binding(get: { unsure != nil }, set: { if !$0 { unsure = nil } }), presenting: unsure) { folder in
            Button("Use this folder") { connect(folder, evenIfUnsure: true) }
            Button("Choose another", role: .cancel) {
                Task {
                    // The question has to be gone before iOS shows the next screen.
                    try? await Task.sleep(for: .seconds(0.5))
                    isChoosing = true
                }
            }
        } message: { folder in
            Text("“\(folder.lastPathComponent)” does not look like an Obsidian vault.")
        }
    }

    @ViewBuilder private var start: some View {
        Section {
            Button {
                if let sample = TestSupport.vault() { connect(sample) } else { isChoosing = true }
            } label: {
                Label("Choose your vault", systemImage: "folder.badge.plus")
            }
            .accessibilityIdentifier("chooseVault")
        } footer: {
            Text("Dawnline makes a folder in your vault with two notes, Tasks and Routine. Tick or change something in one app and it changes in the other. Your other notes are never opened or changed.")
        }
        Section("Where to find it") {
            Label("**iCloud Drive**, in the Obsidian folder", systemImage: "icloud")
            Label("**On My iPhone**, in the Obsidian folder", systemImage: "iphone")
        }
    }

    @ViewBuilder private func connected(_ link: VaultLink) -> some View {
        Section {
            LabeledContent("Vault", value: link.name)
            if let problem = model.vaultProblem {
                Label { Text(problem.localizedDescription) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                if problem == .lost { Button("Choose your vault again") { isChoosing = true } }
            } else {
                LabeledContent("Last synced") {
                    if let date = model.lastVaultSync { Text(date, format: .dateTime.hour().minute()) } else { ProgressView() }
                }
            }
            Button("Open in Obsidian") { open(link) }
        } footer: {
            Text("Syncs whenever Dawnline is open. What you delete in Obsidian goes to the bin here.")
        }
        Section {
            example("- [ ] Call mom", "A to-do")
            example("- [ ] Pay rent 📅 2027-01-01", "With a date")
            example("## Work", "A folder")
            example("- Stretch (5 min)", "A task in the Routine note")
        } header: {
            Text("Writing in Obsidian")
        } footer: {
            Text("Dates, times, repeats and priorities are written the way the Tasks plugin does. Each line ends with a short code that Dawnline uses to recognise it.")
        }
        Section {
            Button("Disconnect", role: .destructive) { isDisconnecting = true }
                .confirmationDialog("Disconnect your vault?", isPresented: $isDisconnecting, titleVisibility: .visible) {
                    Button("Disconnect", role: .destructive) { model.disconnectVault() }
                } message: {
                    Text("Your tasks stay in Dawnline, and the two notes stay in your vault.")
                }
        }
    }

    private func example(_ line: String, _ meaning: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(line).font(.callout.monospaced())
            Text(meaning).font(.footnote).foregroundStyle(Palette.soft)
        }
        .accessibilityElement(children: .combine)
    }

    private func connect(_ folder: URL, evenIfUnsure: Bool = false) {
        Task { if await model.connectVault(folder, evenIfUnsure: evenIfUnsure) == .unsure { unsure = folder } }
    }

    private func open(_ link: VaultLink) {
        var address = URLComponents()
        address.scheme = "obsidian"
        address.host = "open"
        // Without a path, Dawnline does not know which vault it is in.
        if !link.path.isEmpty {
            address.queryItems = [URLQueryItem(name: "vault", value: link.name), URLQueryItem(name: "file", value: "\(link.path)/\(VaultSync.tasksNote)")]
        }
        guard let url = address.url else { return }
        openURL(url) { opened in if !opened { model.problem = "Obsidian is not installed on this iPhone." } }
    }
}
