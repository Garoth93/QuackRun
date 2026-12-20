import Foundation
import QuackCore

/// The data file lives in the App Group: the app writes it, the widget reads
/// it and its buttons (eat, cuddle) update it. Every write is a coordinated
/// read-modify-write, so a widget tap and the app never overwrite each other.
enum SharedStore {
    static let configuredGroup = "group.com.garoth93.quackrun"

    /// The App Group actually available to this process (read from the
    /// provisioning profile: sideload signers may rename it).
    static let groupID: String? = {
        var candidates: [String] = []
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url) {
            candidates = ProvisioningProfile.appGroups(from: data)
        }
        if let declared = Bundle.main.object(forInfoDictionaryKey: "QRAppGroup") as? String, !declared.isEmpty {
            candidates.append(declared)
        }
        candidates.append(configuredGroup)
        var seen = Set<String>()
        let ordered = candidates.filter { seen.insert($0).inserted }
        let preferred = ProvisioningProfile.pickGroup(configured: configuredGroup, available: ordered)
        for id in [preferred].compactMap({ $0 }) + ordered {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) != nil { return id }
        }
        return nil
    }()

    static var containerURL: URL? {
        groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }

    static var isShared: Bool { containerURL != nil }

    /// App Group if available, else the app's own Application Support (the
    /// widget then shows a placeholder).
    static var dataURL: URL {
        if let c = containerURL { return c.appendingPathComponent(AppData.fileName) }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent(AppData.fileName)
    }

    static func load() -> AppData {
        var out: Data?
        var err: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: dataURL, options: [], error: &err) { url in
            out = try? Data(contentsOf: url)
        }
        guard let out, let data = try? AppData.decode(out) else { return AppData() }
        return data
    }

    /// Read, change, write — atomically with respect to the other process.
    @discardableResult
    static func update(_ change: (inout AppData) -> Void) -> AppData {
        var result = AppData()
        var err: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: dataURL, options: .forMerging, error: &err) { url in
            var data = (try? Data(contentsOf: url)).flatMap { try? AppData.decode($0) } ?? AppData()
            let before = data
            change(&data)
            if data != before {
                data.revision += 1
                if let bytes = try? data.encoded() { try? bytes.write(to: url, options: .atomic) }
            }
            result = data
        }
        return result
    }

    /// Replaces everything (restore from backup).
    static func replace(with data: AppData) {
        update { $0 = data }
    }
}
