/// The lantern face a link always has: same link, same face, on every phone.
///
/// A port of the Android `LinkFace.java`; the rule is in docs/LINK-FACES.md.
/// It helps a person tell cards apart and proves nothing: different links can
/// share a face, and only a full readback lights a lantern. The numbers are
/// printed on people's labels, so the mapping must never change.
public struct LinkFace: Hashable {
    static let eyeKinds = 6, mouthKinds = 5, crownKinds = 4
    public static let count = eyeKinds * mouthKinds * crownKinds
    /// The app's own face, for when there is no link. No link is ever given it.
    public static let brand = LinkFace(number: 0)

    public let number: Int
    public var eyes: Int { number % LinkFace.eyeKinds }
    public var mouth: Int { number / LinkFace.eyeKinds % LinkFace.mouthKinds }
    public var crown: Int { number / LinkFace.eyeKinds / LinkFace.mouthKinds }

    public init(number: Int) {
        self.number = number
    }

    public init(link: String?) {
        guard let link, let same = LinkFace.same(link) else {
            self = .brand
            return
        }
        let hash = SHA256.hash(Array(("nfcraft-face-1\n" + same).utf8))
        let n = hash.prefix(4).reduce(0) { $0 << 8 | Int($1) }
        self.init(number: 1 + n % (LinkFace.count - 1))
    }

    /// Spellings that are the same address by definition: host in any case,
    /// the default port, and an empty path. Everything else, tracking included,
    /// is part of what the card holds and changes the face.
    private static func same(_ link: String) -> String? {
        var host = LinkInput.host(link)
        guard !host.isEmpty else { return nil }
        let rest = String(link.dropFirst(8 + host.count))
        host = host.lowercased()
        if host.hasSuffix(":443") { host.removeLast(4) }
        return "https://" + host + (rest.hasPrefix("/") ? rest : "/" + rest)
    }
}

/// FIPS 180-4 SHA-256, so the package needs no system framework. It names
/// faces; nothing secret and no security decision goes through it.
enum SHA256 {
    private static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]

    static func hash(_ message: [UInt8]) -> [UInt8] {
        var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
                           0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var data = message + [0x80]
        while data.count % 64 != 56 { data.append(0) }
        let bits = UInt64(message.count) * 8
        for shift in stride(from: 56, through: 0, by: -8) {
            data.append(UInt8(truncatingIfNeeded: bits >> UInt64(shift)))
        }
        func rotate(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
        for block in stride(from: 0, to: data.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 64)
            for i in 0..<16 {
                w[i] = data[(block + i * 4)..<(block + i * 4 + 4)].reduce(0) { $0 << 8 | UInt32($1) }
            }
            for i in 16..<64 {
                let s0 = rotate(w[i - 15], 7) ^ rotate(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotate(w[i - 2], 17) ^ rotate(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var v = h
            for i in 0..<64 {
                let s1 = rotate(v[4], 6) ^ rotate(v[4], 11) ^ rotate(v[4], 25)
                let choice = (v[4] & v[5]) ^ (~v[4] & v[6])
                let t1 = v[7] &+ s1 &+ choice &+ k[i] &+ w[i]
                let s0 = rotate(v[0], 2) ^ rotate(v[0], 13) ^ rotate(v[0], 22)
                let majority = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
                v = [t1 &+ s0 &+ majority, v[0], v[1], v[2], v[3] &+ t1, v[4], v[5], v[6]]
            }
            for i in 0..<8 { h[i] = h[i] &+ v[i] }
        }
        return h.flatMap { word in [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: word >> UInt32($0)) } }
    }
}
