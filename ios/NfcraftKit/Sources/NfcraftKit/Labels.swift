/// Which label goes where on a printed sheet, and what a label may say.
/// Same size and rules as the Android `LabelSheet.java`.
public enum Labels {
    /// Points per millimetre.
    public static let mm = 72 / 25.4
    /// Fits on a bank-card-sized card, three across on both A4 and US Letter.
    public static let width = 62 * mm, height = 34 * mm
    static let margin = 5 * mm

    public static func columns(_ paper: Double) -> Int { max(0, Int((paper - 2 * margin) / width)) }

    public static func rows(_ paper: Double) -> Int { max(0, Int((paper - 2 * margin) / height)) }

    /// What each place on the sheet gets. One page is filled with copies, shared
    /// out evenly and kept together, since several cards often hold one link.
    public static func places(_ links: [String], perPage: Int) -> [String] {
        guard perPage > 0, !links.isEmpty else { return [] }
        let each = max(1, perPage / links.count)
        let extra = links.count < perPage ? perPage % links.count : 0
        return links.enumerated().flatMap { i, link in
            Array(repeating: link, count: each + (i < extra ? 1 : 0))
        }
    }

    /// What tells two links on one site apart. A query can hold anything, so
    /// only its presence shows.
    public static func path(of link: String) -> String {
        let rest = link.dropFirst(8 + LinkInput.host(link).count)
        let query = rest.firstIndex(of: "?")
        var path = String(rest[..<(query ?? rest.endIndex)])
        if path == "/" { path = "" }
        return query == nil ? path : path + "?…"
    }

    /// One or two lines of eighteen characters; a longer path keeps both its ends.
    public static func lines(_ path: String) -> [String] {
        if path.isEmpty { return [] }
        if path.count <= 18 { return [path] }
        let short = path.count > 36 ? path.prefix(17) + "…" + path.suffix(18) : Substring(path)
        return [String(short.prefix(18)), String(short.dropFirst(18))]
    }
}
