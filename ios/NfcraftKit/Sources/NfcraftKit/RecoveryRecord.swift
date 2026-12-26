/// What this app remembers about one card it has not finished: a port of
/// `Ndef.Recovery` in the Android writer.
///
/// It follows the write page by page. `now` is what the card must hold, and at
/// most one page is in doubt because its answer never came. Anything else on
/// the card was put there by someone else. A staged header proves nothing: it
/// is the same `03 00 D1 01` for every writer.
///
/// Contains the UID and the card's previous content: keep it on the device,
/// out of logs, backups of shared data and analytics.
public struct RecoveryRecord: Equatable {
    public let uid: [UInt8]
    /// The area before the first page of the first attempt was sent.
    public let original: [UInt8]
    public let target: String
    private var now: [UInt8]
    private var doubt: Ndef.Step?
    /// The card failed its proof, and is not trusted again by itself.
    public private(set) var distrusted = false

    public init(uid: [UInt8], original: [UInt8], target: String) {
        self.uid = uid
        self.original = original
        self.target = target
        self.now = original
    }

    /// The same operation, continued from what the card holds now.
    func resumed(from current: [UInt8]) -> RecoveryRecord {
        var record = RecoveryRecord(uid: uid, original: original, target: target)
        record.now = current
        return record
    }

    /// Call before a page is sent.
    mutating func attempt(_ step: Ndef.Step) {
        doubt = step
    }

    /// Call after the card confirmed that page.
    mutating func landed() {
        guard let step = doubt else { return }
        let start = RecoveryRecord.offset(step)
        now.replaceSubrange(start..<(start + 4), with: step.data)
        doubt = nil
    }

    /// Call when the card is known not to have taken that page.
    mutating func refused() {
        doubt = nil
    }

    func distrust() -> RecoveryRecord {
        var record = self
        record.distrusted = true
        return record
    }

    /// Nothing this app sent can be on the card.
    var changedNothing: Bool {
        doubt == nil && now == original
    }

    /// True only when the card holds this app's own unfinished work, and some
    /// of it is there. An untouched card earns nothing from a record.
    func matches(uid cardUID: [UInt8], target destination: String, current: [UInt8]) -> Bool {
        guard !distrusted, uid == cardUID, target == destination,
              current.count == now.count, current != original else { return false }
        if current == now { return true }
        guard let step = doubt else { return false }
        var withDoubt = now
        let start = RecoveryRecord.offset(step)
        withDoubt.replaceSubrange(start..<(start + 4), with: step.data)
        return current == withDoubt
    }

    /// What the card must hold, byte for byte, once the recorded write is complete.
    func completed(_ profile: TagProfile) throws -> [UInt8] {
        let area = try Ndef.encodeArea(target, profile: profile, current: original)
        return area + original.dropFirst(area.count)
    }

    private static func offset(_ step: Ndef.Step) -> Int {
        (step.page - Ndef.firstPage) * 4
    }
}
