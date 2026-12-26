import Foundation
import NfcraftKit

/// The little this app keeps: the link, the choice of Write or Read, and up to
/// ten recent links. Cards are never saved. The folder is marked to stay out of
/// iCloud and computer backups; without that mark nothing is written.
struct Saved: Codable, Equatable {
    var link = ""
    var readOnly = false
    var recent: [String] = []
}

final class Store {
    private let file: URL

    init(folder: URL? = nil) {
        let base = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        file = base.appendingPathComponent("nfcraft", isDirectory: true).appendingPathComponent("links.json")
    }

    func load() -> Saved {
        // A damaged file cannot choose a destination; the app starts fresh.
        guard let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            return Saved()
        }
        return saved
    }

    /// False when it was not kept; what was there before then still is.
    func save(_ saved: Saved) -> Bool {
        var folder = file.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try JSONEncoder().encode(saved).write(to: file, options: [.atomic, .completeFileProtection])
            return true
        } catch {
            return false
        }
    }
}
