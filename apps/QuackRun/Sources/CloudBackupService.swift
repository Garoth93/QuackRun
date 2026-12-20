import Foundation
import SwiftUI
import QuackCore

/// Automatic backups in iCloud Drive, shared container
/// `iCloud.com.garoth93.backup` › Documents › QuackRun (in Files: iCloud
/// Drive › Backup › QuackRun), same procedure as the other apps. One JSON per
/// day plus "latest", with the state of every species. Written after
/// changes, when the app goes to background and from the background refresh.
/// Strava tokens and client id/secret are never written (Keychain only).
@MainActor
@Observable
final class CloudBackupService {
    static let shared = CloudBackupService()

    /// nil = not checked yet; false = iCloud off / not signed in / no entitlement.
    private(set) var available: Bool?
    private(set) var isWorking = false
    private(set) var lastBackupAt: Date? = UserDefaults.standard.object(forKey: Keys.lastAt) as? Date
    private(set) var lastError: String?
    private(set) var entries: [CloudBackupPlan.Entry] = []
    /// Set when an empty app finds a backup: RootView shows the guided restore.
    var offerRestore = false

    @ObservationIgnored private var scheduled: Task<Void, Never>?

    private enum Keys {
        static let fingerprint = "cloudBackup.fingerprint"
        static let lastAt = "cloudBackup.lastAt"
        static let restoreOffered = "cloudBackup.restoreOffered"
    }

    private var model: AppModel { AppModel.shared }

    /// Resolving the ubiquity container can block: always off the main thread.
    nonisolated static func folderURL() async -> URL? {
        await Task.detached(priority: .utility) { () -> URL? in
            guard let container = FileManager.default.url(forUbiquityContainerIdentifier: CloudBackupPlan.containerID) else { return nil }
            let folder = container.appendingPathComponent("Documents", isDirectory: true)
                .appendingPathComponent(CloudBackupPlan.folderName, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }.value
    }

    /// After a change: back up a few seconds later (many changes → one write).
    func schedule() {
        guard model.data.settings.cloudBackup else { return }
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            await self?.backup(force: false)
        }
    }

    /// Writes the backup if the content changed (or `force`). An empty app
    /// never overwrites existing backups.
    @discardableResult
    func backup(force: Bool) async -> Bool {
        let data = model.data
        guard force || data.settings.cloudBackup, !data.isEmpty else { return false }
        let file = BackupFile(data: data)
        let fp = CloudBackupPlan.fingerprint(file)
        if !force, fp == UserDefaults.standard.string(forKey: Keys.fingerprint) { return false }
        guard let bytes = try? file.encoded() else { return false }
        isWorking = true
        defer { isWorking = false }
        guard let folder = await Self.folderURL() else {
            available = false
            if force { lastError = "iCloud Drive non disponibile: controlla di aver fatto l'accesso a iCloud e che iCloud Drive sia attivo." }
            return false
        }
        available = true
        let now = Date()
        let result = await Task.detached(priority: .utility) { () -> String? in
            do {
                try Self.coordinatedWrite(bytes, to: folder.appendingPathComponent(CloudBackupPlan.dailyName(for: now)))
                try Self.coordinatedWrite(bytes, to: folder.appendingPathComponent(CloudBackupPlan.latestName))
                let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
                for name in CloudBackupPlan.namesToPrune(names) {
                    Self.coordinatedDelete(folder.appendingPathComponent(name))
                }
                return nil
            } catch {
                return error.localizedDescription
            }
        }.value
        if let result {
            lastError = "Backup su iCloud non riuscito: \(result)"
            return false
        }
        lastError = nil
        lastBackupAt = now
        UserDefaults.standard.set(now, forKey: Keys.lastAt)
        UserDefaults.standard.set(fp, forKey: Keys.fingerprint)
        return true
    }

    nonisolated private static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { target in
            do { try data.write(to: target, options: .atomic) } catch { writeError = error }
        }
        if let e = coordError ?? writeError { throw e }
    }

    nonisolated private static func coordinatedDelete(_ url: URL) {
        var err: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forDeleting, error: &err) { target in
            try? FileManager.default.removeItem(at: target)
        }
    }

    /// Downloads (if needed) and reads an iCloud file; nil after ~30 s.
    nonisolated private static func coordinatedRead(_ url: URL, attempts: Int = 60) async -> Data? {
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        for _ in 0..<attempts {
            var coordError: NSError?
            var out: Data?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordError) { target in
                out = try? Data(contentsOf: target)
            }
            if let out { return out }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    // MARK: Restore

    func refreshEntries() async {
        guard let folder = await Self.folderURL() else {
            available = false
            entries = []
            return
        }
        available = true
        let names = await Task.detached(priority: .userInitiated) {
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        }.value
        entries = CloudBackupPlan.entries(fromFileNames: names)
    }

    func load(_ entry: CloudBackupPlan.Entry) async throws -> BackupFile {
        guard let folder = await Self.folderURL() else { throw BackupError.unreadable }
        let url = folder.appendingPathComponent(entry.name)
        guard let data = await Task.detached(priority: .userInitiated, operation: { await Self.coordinatedRead(url) }).value else {
            throw BackupError.unreadable
        }
        return try BackupFile.decode(data)
    }

    func restore(_ entry: CloudBackupPlan.Entry) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let file = try await load(entry)
            model.restore(file)
            UserDefaults.standard.set(CloudBackupPlan.fingerprint(BackupFile(data: model.data)), forKey: Keys.fingerprint)
            lastError = nil
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Empty app + backups in iCloud → guided restore (asked once).
    func offerRestoreIfNeeded() async {
        guard model.data.isEmpty, !UserDefaults.standard.bool(forKey: Keys.restoreOffered) else { return }
        await refreshEntries()
        guard !entries.isEmpty, model.data.isEmpty else { return }
        UserDefaults.standard.set(true, forKey: Keys.restoreOffered)
        offerRestore = true
    }
}

/// Restore from iCloud: list of backups, preview, confirm.
struct CloudRestoreView: View {
    let firstLaunch: Bool
    @Environment(CloudBackupService.self) private var cloud
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var choice: CloudBackupPlan.Entry?
    @State private var preview: BackupFile?
    @State private var loading = false
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            List {
                if firstLaunch {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: "icloud.and.arrow.down.fill").font(.system(size: 40)).foregroundStyle(Theme.orange)
                            Text("Bentornato!").font(.title2.weight(.bold))
                            Text("In iCloud Drive c'è un backup di QuackRun. Vuoi ripristinare le tue creature?").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section {
                    if cloud.entries.isEmpty {
                        Text(cloud.available == false ? "iCloud Drive non disponibile." : "Nessun backup trovato.").foregroundStyle(.secondary)
                    }
                    ForEach(cloud.entries) { entry in
                        Button {
                            choice = entry
                            Task { await loadPreview(entry) }
                        } label: {
                            HStack {
                                Image(systemName: entry.isLatest ? "clock.arrow.circlepath" : "doc.text").foregroundStyle(Theme.orange)
                                Text(title(entry)).foregroundStyle(.primary)
                                Spacer()
                                if choice == entry {
                                    if loading { ProgressView() } else { Image(systemName: "checkmark").foregroundStyle(Theme.orange) }
                                }
                            }
                        }
                    }
                } header: {
                    Text("Backup in iCloud Drive › Backup › QuackRun")
                } footer: {
                    Text("Il ripristino sostituisce i dati dell'app con quelli del backup. Le credenziali Strava non sono nel backup: dopo il ripristino ricollega Strava.")
                }
                if let preview, choice != nil {
                    Section {
                        ForEach(preview.data.species.values.sorted { $0.speciesID < $1.speciesID }, id: \.speciesID) { st in
                            let sp = SpeciesCatalog.species(st.speciesID)
                            LabeledContent(st.petName ?? sp.name, value: "\(sp.levelName(PetEngine.level(species: sp, state: st))) · \(QuackFormat.km(st.totalKm))")
                        }
                        LabeledContent("Allenamenti", value: "\(preview.data.activities.count)")
                        LabeledContent("Salvato il", value: "\(QuackFormat.dayMonthYear(preview.exportedAt)), \(QuackFormat.time(preview.exportedAt))")
                        Button {
                            if model.data.isEmpty { Task { await doRestore() } } else { confirm = true }
                        } label: {
                            Label("Ripristina", systemImage: "arrow.counterclockwise").font(.headline)
                        }
                        .disabled(cloud.isWorking)
                    }
                }
                if let e = cloud.lastError {
                    Section { Text(e).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Ripristina da iCloud")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(firstLaunch ? "Inizia da zero" : "Chiudi") { dismiss() }
                }
            }
            .confirmationDialog("Sostituire i dati attuali?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Ripristina il backup", role: .destructive) { Task { await doRestore() } }
            } message: { Text("Creature, allenamenti e impostazioni attuali verranno sostituiti da quelli del backup.") }
            .task {
                await cloud.refreshEntries()
                if let first = cloud.entries.first, choice == nil {
                    choice = first
                    await loadPreview(first)
                }
            }
        }
    }

    private func doRestore() async {
        guard let choice else { return }
        await cloud.restore(choice)
        if cloud.lastError == nil {
            model.show("Backup ripristinato")
            dismiss()
        }
    }

    private func title(_ e: CloudBackupPlan.Entry) -> String {
        if let d = e.day { return QuackFormat.dayMonthYear(d).capitalized }
        return "Ultimo backup"
    }

    private func loadPreview(_ entry: CloudBackupPlan.Entry) async {
        loading = true
        preview = try? await cloud.load(entry)
        loading = false
    }
}
