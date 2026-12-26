import Foundation

/// Turns what people actually type or paste into the exact link a card can
/// hold, without ever changing where it leads. Anything it cannot tidy safely
/// comes back unchanged for `Ndef.problem` to explain.
///
/// A port of the Android `LinkInput.java`. Hosts with letters that the two
/// IDNA standards read differently (such as ß) are left alone here, where
/// Java would pick the older reading.
public enum LinkInput {

    public static func tidy(_ text: String) -> String {
        var value = text.trimmingASCIIWhitespace()
        guard !value.isEmpty, value.utf16.count <= 2048 else { return value }
        for scalar in value.unicodeScalars
        where scalar.properties.isWhitespace || scalar.properties.generalCategory == .control {
            return value
        }
        let lower = value.lowercased()
        if lower.hasPrefix("https://") {
            value = "https://" + String(value.unicodeScalars.dropFirst(8))
        } else if !lower.contains(":"), !value.contains("@"), looksLikeHost(value) {
            value = "https://" + value
        } else {
            return value
        }
        let rest = value.unicodeScalars.dropFirst(8)
        let cut = rest.firstIndex(where: isEndOfHost) ?? rest.endIndex
        guard let host = ascii(host: String(rest[..<cut])) else { return value }
        return "https://" + host + escape(String(rest[cut...]))
    }

    /// The part people recognise, port included.
    public static func host(_ link: String?) -> String {
        guard let link, link.hasPrefix("https://") else { return "" }
        let rest = link.unicodeScalars.dropFirst(8)
        return String(rest[..<(rest.firstIndex(where: isEndOfHost) ?? rest.endIndex)])
    }

    private static func isEndOfHost(_ c: Unicode.Scalar) -> Bool {
        c == "/" || c == "?" || c == "#"
    }

    private static func looksLikeHost(_ value: String) -> Bool {
        let all = value.unicodeScalars
        let host = all[..<(all.firstIndex(where: isEndOfHost) ?? all.endIndex)]
        guard let dot = host.lastIndex(of: "."), dot > host.startIndex, let last = host.last, last != "." else {
            return false
        }
        return last.properties.generalCategory != .decimalNumber
    }

    /// Percent-encodes only non-ASCII characters; existing escapes stay as they are.
    private static func escape(_ value: String) -> String {
        var out = ""
        for scalar in value.unicodeScalars {
            if scalar.value < 127 {
                out.unicodeScalars.append(scalar)
            } else {
                for byte in String(scalar).utf8 { out += "%" + Ndef.hex([byte]) }
            }
        }
        return out
    }

    // MARK: Hosts in other scripts

    /// The IDNA form of a host (and port), or nil when it is not plain letters,
    /// marks and digits whose meaning every browser agrees on.
    private static func ascii(host: String) -> String? {
        if host.unicodeScalars.allSatisfy({ $0.value < 127 }) { return host }
        // The full stops of East Asian keyboards separate labels too.
        let dotted = String(String.UnicodeScalarView(host.unicodeScalars.map {
            [0x3002, 0xFF0E, 0xFF61].contains($0.value) ? "." : $0
        }))
        var labels: [String] = []
        for label in dotted.split(separator: ".", omittingEmptySubsequences: false) {
            if label.unicodeScalars.allSatisfy({ $0.value < 127 }) {
                labels.append(String(label))
                continue
            }
            let folded = String(label).lowercased().precomposedStringWithCompatibilityMapping
            for scalar in folded.unicodeScalars {
                // ß, final sigma and the joiners differ between IDNA 2003 and 2008.
                if [0xDF, 0x3C2, 0x200C, 0x200D].contains(scalar.value) { return nil }
                switch scalar.properties.generalCategory {
                case .lowercaseLetter, .modifierLetter, .otherLetter, .nonspacingMark, .spacingMark, .decimalNumber:
                    break
                default:
                    if scalar != "-" && scalar != "\u{30FB}" { return nil }
                }
            }
            if folded.unicodeScalars.allSatisfy({ $0.value < 127 }) {
                labels.append(folded)
            } else {
                labels.append("xn--" + punycode(Array(folded.unicodeScalars.map { Int($0.value) })))
            }
        }
        return labels.joined(separator: ".")
    }

    /// RFC 3492.
    static func punycode(_ input: [Int]) -> String {
        let base = 36, tMin = 1, tMax = 26
        func digit(_ d: Int) -> Unicode.Scalar { Unicode.Scalar(UInt8(d < 26 ? 97 + d : 22 + d)) }
        var out = String.UnicodeScalarView()
        for c in input where c < 128 { out.append(Unicode.Scalar(UInt8(c))) }
        let basic = out.count
        var handled = basic, n = 128, delta = 0, bias = 72
        if basic > 0 { out.append("-") }
        while handled < input.count {
            let next = input.filter { $0 >= n }.min()!
            delta += (next - n) * (handled + 1)
            n = next
            for c in input {
                if c < n { delta += 1 }
                guard c == n else { continue }
                var q = delta, k = base
                while true {
                    let t = k <= bias ? tMin : k >= bias + tMax ? tMax : k - bias
                    if q < t { break }
                    out.append(digit(t + (q - t) % (base - t)))
                    q = (q - t) / (base - t)
                    k += base
                }
                out.append(digit(q))
                // Bias adaptation.
                delta = handled == basic ? delta / 700 : delta / 2
                delta += delta / (handled + 1)
                k = 0
                while delta > (base - tMin) * tMax / 2 {
                    delta /= base - tMin
                    k += base
                }
                bias = k + (base - tMin + 1) * delta / (delta + 38)
                delta = 0
                handled += 1
            }
            delta += 1
            n += 1
        }
        return String(out)
    }
}
