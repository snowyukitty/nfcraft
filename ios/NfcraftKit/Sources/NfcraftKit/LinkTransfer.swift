/// Bounded, portable plain text that moves recent links between phones, one
/// per line, in the same form as the Android app. Never drops an existing link
/// and never accepts part of what was pasted.
public enum LinkTransfer {
    /// Why a pasted list was refused as a whole.
    public enum Refused: Error, Equatable {
        case tooMuch, control, badLine(Int), nothing, full
    }

    public static let maxText = 4096

    public static func merge(_ existing: [String], _ text: String) throws -> [String] {
        if text.utf16.count > maxText { throw Refused.tooMuch }
        if text.unicodeScalars.contains(where: { $0.value < 32 && ![9, 10, 13].contains($0.value) }) {
            throw Refused.control
        }
        var imported: [String] = []
        // By scalar: Swift reads CR LF as one character, which is not "\n".
        let lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
        for (i, line) in lines.enumerated() {
            let value = String(line).trimmingASCIIWhitespace()
            if value.isEmpty { continue }
            if Ndef.problem(value) != nil { throw Refused.badLine(i + 1) }
            if !imported.contains(value) { imported.append(value) }
            if imported.count > RecentURLs.limit { throw Refused.tooMuch }
        }
        if imported.isEmpty { throw Refused.nothing }
        let merged = existing + imported.filter { !existing.contains($0) }
        if merged.count > RecentURLs.limit { throw Refused.full }
        return merged
    }

    public static func export(_ entries: [String]) -> String {
        entries.joined(separator: "\n")
    }
}
