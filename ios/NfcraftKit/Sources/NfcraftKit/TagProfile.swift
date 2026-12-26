/// Exact NXP NTAG21x profiles, a port of the Android `TagProfile.java`.
/// Geometry comes only from an exact GET_VERSION answer, never from a UID or
/// a capability container alone.
public struct TagProfile: Equatable {
    public let name: String
    /// Bytes of the CC-advertised NDEF area, not of the whole chip.
    public let capacity: Int
    public let dynamicLockPage: Int
    public let version: [UInt8]
    public let cc: [UInt8]

    public var lastNdefPage: Int { Ndef.firstPage + capacity / 4 - 1 }

    private init(_ name: String, storage: UInt8, ccSize: UInt8, dynamicLockPage: Int) {
        self.name = name
        self.capacity = Int(ccSize) * 8
        self.dynamicLockPage = dynamicLockPage
        self.version = [0x00, 0x04, 0x04, 0x02, 0x01, 0x00, storage, 0x03]
        self.cc = [0xE1, 0x10, ccSize, 0x00]
    }

    public static let ntag213 = TagProfile("NTAG213", storage: 0x0F, ccSize: 0x12, dynamicLockPage: 0x28)
    public static let ntag215 = TagProfile("NTAG215", storage: 0x11, ccSize: 0x3E, dynamicLockPage: 0x82)
    public static let ntag216 = TagProfile("NTAG216", storage: 0x13, ccSize: 0x6D, dynamicLockPage: 0xE2)
    public static let all = [ntag213, ntag215, ntag216]

    public static func identify(_ version: [UInt8]) -> TagProfile? {
        all.first { $0.version == version }
    }

    /// The write fence. Every page write passes through here first.
    public func isSafePage(_ page: Int, _ data: [UInt8]) -> Bool {
        page >= Ndef.firstPage && page <= lastNdefPage && data.count == 4
    }
}
