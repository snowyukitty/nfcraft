/// Deliberately narrow NFC Forum Type 2, single HTTPS URI encoder.
///
/// A port of `nfcraft/ndef.py` by way of the Android `Ndef.java`. The rules are
/// intentionally identical so a card written by an iPhone, an Android phone or
/// the PC/SC path carries byte-for-byte the same area, and still decodes under
/// the Python tooling. `ios/tools/check.sh` diffs this against the Python
/// reference; keep all three in step if any of them changes.
public enum Ndef {

    public static let firstPage = 0x04
    public static let maxURLBytes = 200
    /// The Lock Control TLV every factory NTAG213 carries. Kept when rewriting.
    static let lockTLV: [UInt8] = [0x01, 0x03, 0xA0, 0x0C, 0x34]

    /// One four-byte page write.
    public struct Step: Equatable {
        public let page: Int
        public let data: [UInt8]

        public init(page: Int, data: [UInt8]) {
            self.page = page
            self.data = data
        }
    }

    public enum EncodeError: Error, Equatable {
        case invalid(String)
        case tooLarge(String)
    }

    /// What is wrong with a link. A screen has its own words for each; `text`
    /// is the English wording shared with the Python and Android writers.
    public enum LinkProblem: Equatable, CaseIterable {
        case empty, notASCII, tooLong, backslash, notHTTPS, fragment, login, port, host

        public var text: String {
            switch self {
            case .empty: return "Enter an HTTPS destination."
            case .notASCII: return "Use an ASCII HTTPS URL; encode Unicode with IDNA or percent escapes."
            case .tooLong: return "URL is too long (maximum \(maxURLBytes) bytes)."
            case .backslash: return "URL contains a backslash."
            case .notHTTPS: return "An HTTPS URL is required."
            case .fragment: return "An HTTPS URL without a fragment is required."
            case .login: return "An HTTPS URL without credentials is required."
            case .port: return "Malformed port."
            case .host: return "Use a valid ASCII DNS hostname."
            }
        }
    }

    /// Returns a human-readable problem, or nil when the URL is acceptable.
    public static func validate(_ url: String) -> String? {
        problem(url)?.text
    }

    /// Mirrors `validate_https()` without the production-domain checks, which
    /// belong to the desktop provisioning flow rather than a rewrite tool.
    public static func problem(_ url: String) -> LinkProblem? {
        if url.isEmpty {
            return .empty
        }
        if url.unicodeScalars.contains(where: { $0.value < 33 || $0.value >= 127 }) {
            return .notASCII
        }
        // ASCII from here on, so scalars, UTF-8 bytes and characters coincide.
        let bytes = Array(url.utf8)
        if bytes.count > maxURLBytes {
            return .tooLong
        }
        if bytes.contains(UInt8(ascii: "\\")) {
            return .backslash
        }
        if !url.hasPrefix("https://") {
            return .notHTTPS
        }
        if bytes.contains(UInt8(ascii: "#")) {
            return .fragment
        }
        let rest = bytes[8...]
        let cut = rest.firstIndex { $0 == UInt8(ascii: "/") || $0 == UInt8(ascii: "?") } ?? rest.endIndex
        let authority = Array(rest[rest.startIndex..<cut])
        if authority.contains(UInt8(ascii: "@")) {
            return .login
        }
        var host = authority
        if let colon = authority.lastIndex(of: UInt8(ascii: ":")) {
            host = Array(authority[..<colon])
            // As urlsplit() reads it: an empty port means the default, and a
            // present one must be ASCII digits in 0...65535. (The Java port
            // differs on both; ios/tools/parity-cases.json pins this side.)
            let port = authority[(colon + 1)...]
            if !port.isEmpty {
                guard port.allSatisfy({ $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }),
                      port.reduce(0, { min($0 * 10 + Int($1 - UInt8(ascii: "0")), 65_536) }) <= 65_535 else {
                    return .port
                }
            }
        }
        host = host.map { $0 >= UInt8(ascii: "A") && $0 <= UInt8(ascii: "Z") ? $0 + 32 : $0 }
        if host.isEmpty || host.count > 253 {
            return .host
        }
        for label in host.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        where !isDnsLabel(Array(label)) {
            return .host
        }
        return nil
    }

    private static func isDnsLabel(_ label: [UInt8]) -> Bool {
        let n = label.count
        guard (1...63).contains(n) else { return false }
        for (i, c) in label.enumerated() {
            let alnum = (c >= UInt8(ascii: "a") && c <= UInt8(ascii: "z"))
                || (c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9"))
            if !alnum && !(c == UInt8(ascii: "-") && i > 0 && i < n - 1) {
                return false
            }
        }
        return true
    }

    /// A single short URI record using NFC URI prefix code 0x04 (https://).
    static func uriRecord(_ url: String) -> [UInt8] {
        let rest = Array(url.utf8.dropFirst(8))
        return [0xD1, 0x01, UInt8(1 + rest.count), 0x55, 0x04] + rest
    }

    /// The exact bytes the NDEF area should hold, padded to whole pages, in
    /// the layout `current` already uses. Without `current` this is the factory
    /// layout of the profile; for NTAG215 that is `encode_area()` in Python.
    ///
    /// Unlike the Java port, an invalid URL is refused here rather than left
    /// to the caller.
    public static func encodeArea(_ url: String, profile: TagProfile = .ntag215,
                                  current: [UInt8]? = nil) throws -> [UInt8] {
        if let problem = validate(url) {
            throw EncodeError.invalid(problem)
        }
        let record = uriRecord(url)
        if record.count >= 255 {
            throw EncodeError.tooLarge("Only short NDEF TLVs are supported.")
        }
        let keepsLockTLV = current.map { messageOffset($0) != 0 } ?? (profile == .ntag213)
        var area = keepsLockTLV ? lockTLV : []
        area += [0x03, UInt8(record.count)] + record + [0xFE]
        while area.count % 4 != 0 {
            area.append(0)
        }
        if area.count > profile.capacity {
            throw EncodeError.tooLarge("This link needs \(area.count) bytes; \(profile.name) has"
                + " \(profile.capacity). Use a shorter link.")
        }
        return area
    }

    /// Bytes a valid link needs on a card laid out like `current`, whole pages.
    public static func areaLength(_ url: String, current: [UInt8]) -> Int {
        (messageOffset(current) + uriRecord(url).count + 3 + 3) / 4 * 4
    }

    /// Whether a valid link fits a factory card of this type.
    public static func fits(_ url: String, _ profile: TagProfile) -> Bool {
        areaLength(url, current: profile == .ntag213 ? lockTLV + [0, 0, 0] : []) <= profile.capacity
    }

    /// Where the NDEF message TLV starts: after the factory Lock Control TLV
    /// when the card has one, otherwise at the start of the area.
    static func messageOffset(_ area: [UInt8]) -> Int {
        area.count >= 8 && Array(area.prefix(lockTLV.count)) == lockTLV ? lockTLV.count : 0
    }

    /// Offset of the page that holds the message length: the page that is
    /// staged first and committed last.
    private static func commitOffset(_ target: [UInt8]) -> Int {
        (messageOffset(target) + 1) / 4 * 4
    }

    /// The commit page with a message length of zero.
    private static func stagedPage(_ target: [UInt8]) -> [UInt8] {
        let start = commitOffset(target)
        var page = Array(target[start..<(start + 4)])
        page[messageOffset(target) + 1 - start] = 0
        return page
    }

    /// Strictly decode our own canonical record, or nil. Arbitrary tag data is
    /// deliberately not interpreted: anything this does not recognise is
    /// treated as unfamiliar content, not as something safe to replace.
    public static func decodeArea(_ whole: [UInt8]) -> String? {
        let area = Array(whole.dropFirst(messageOffset(whole)))
        guard area.count >= 8, area[0] == 0x03, area[1] != 0 else { return nil }
        let n = Int(area[1])
        guard area.count >= n + 3, n >= 5 else { return nil }
        let r = Array(area[2..<(2 + n)])
        guard r[0] == 0xD1, r[1] == 0x01, r[3] == 0x55, r[4] == 0x04 else { return nil }
        guard Int(r[2]) == r.count - 4 else { return nil }
        guard area[n + 2] == 0xFE else { return nil }
        let tail = r[5...]
        // US-ASCII only; anything else is not a record this app wrote.
        guard tail.allSatisfy({ $0 < 0x80 }) else { return nil }
        let url = "https://" + String(decoding: tail, as: UTF8.self)
        return validate(url) == nil ? url : nil
    }

    /// Factory-initialised empty TLV, or an all-zero unpopulated user area.
    public static func isEmpty(_ area: [UInt8], profile: TagProfile = .ntag215) -> Bool {
        guard area.count == profile.capacity else { return false }
        let offset = messageOffset(area)
        if area[offset] == 0x03 && area[offset + 1] == 0x00 && area[offset + 2] == 0xFE {
            return true
        }
        return area.allSatisfy { $0 == 0 }
    }

    /// True when an empty TLV is hiding data inside the region about to be written.
    public static func hidesDataUnderEmptyTlv(_ whole: [UInt8], plannedLength planned: Int) -> Bool {
        let offset = messageOffset(whole)
        let area = Array(whole.dropFirst(offset))
        let plannedLength = planned - offset
        guard area.count >= 3, area[0] == 0x03, area[1] == 0x00, area[2] == 0xFE else { return false }
        let end = min(plannedLength, area.count)
        guard end > 3 else { return false }
        return area[3..<end].contains { $0 != 0 }
    }

    /// Expose an empty message first; make the message length visible only
    /// after the body is in place. This reduces partially advertised records.
    /// It does NOT make EEPROM writes atomic.
    ///
    /// Pages the card already holds are left out. The commit step is always
    /// kept and always last; the staged step is dropped only when the card
    /// already advertises a zero-length message, so no length is ever visible
    /// while the body is in flight.
    ///
    /// The complete current area is required: a plan made without it could
    /// overwrite an NTAG213's Lock Control TLV.
    public static func writePlan(_ url: String, current: [UInt8],
                                 profile: TagProfile) throws -> [Step] {
        guard current.count == profile.capacity else {
            throw EncodeError.invalid("The complete current area of the card is required.")
        }
        return steps(try encodeArea(url, profile: profile, current: current), leavingOut: current)
    }

    /// Every step on an NTAG215 that holds nothing yet, for the comparison
    /// with `write_plan()` in the Python reference.
    public static func referencePlan(_ url: String) throws -> [Step] {
        steps(try encodeArea(url), leavingOut: nil)
    }

    private static func steps(_ target: [UInt8], leavingOut known: [UInt8]?) -> [Step] {
        let commit = commitOffset(target)
        var steps = [Step(page: firstPage + commit / 4, data: stagedPage(target))]
        for i in stride(from: 0, to: target.count, by: 4) where i != commit {
            steps.append(Step(page: firstPage + i / 4, data: Array(target[i..<(i + 4)])))
        }
        if let known {
            steps.removeAll { alreadyHolds(known, $0) }
        }
        steps.append(Step(page: firstPage + commit / 4, data: Array(target[commit..<(commit + 4)])))
        return steps
    }

    private static func alreadyHolds(_ area: [UInt8], _ step: Step) -> Bool {
        let offset = (step.page - firstPage) * 4
        guard offset >= 0, offset + 4 <= area.count else { return false }
        return Array(area[offset..<(offset + 4)]) == step.data
    }

    public static func hex(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789ABCDEF")
        var out = ""
        out.reserveCapacity(bytes.count * 2)
        for b in bytes {
            out.append(digits[Int(b >> 4)])
            out.append(digits[Int(b & 0x0F)])
        }
        return out
    }
}
