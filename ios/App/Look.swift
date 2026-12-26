import SwiftUI
import NfcraftKit

/// Colours, type and words. The same paper, pumpkin and forest as on Android.
enum Look {
    static let ink = UIColor(hex: 0x271F19)
    static let cream = UIColor(hex: 0xFFF4DE)
    static let paper = UIColor(hex: 0xFFFDF8)
    static let forest = UIColor(hex: 0x214B40)
    static let soft = UIColor(hex: 0x5B5048)
    static let error = UIColor(hex: 0xA8371A)
    static let track = UIColor(hex: 0xF2E2C4)
    static let pumpkin = UIColor(hex: 0xF9A24B)
    static let light = UIColor(hex: 0xFFF6B8)

    static let sky = UIColor(hex: 0x9FD4F5)
    static let lilac = UIColor(hex: 0xCDBBFF)
    static let sun = UIColor(hex: 0xFFD84D)
    static let leaf = UIColor(hex: 0x7EDC8B)
    static let orange = UIColor(hex: 0xFFB25E)
    static let pink = UIColor(hex: 0xFF9DB8)
    static let coral = UIColor(hex: 0xFF8A70)
    static let butter = UIColor(hex: 0xFFE7A3)

    enum Voice { case body, bold, mono, monoBold }

    /// Bricolage Grotesque for the app's voice; Space Mono only for links and
    /// card IDs, where telling l from 1 matters. Scripts neither one covers use
    /// the system face at the same weight.
    static func font(_ voice: Voice, _ size: CGFloat) -> UIFont {
        let mono = voice == .mono || voice == .monoBold
        let bold = voice == .bold || voice == .monoBold
        let fallback = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular).fontDescriptor
        var attributes: [UIFontDescriptor.AttributeName: Any] = [
            .name: mono ? (bold ? "SpaceMono-Bold" : "SpaceMono-Regular") : "BricolageGrotesque-96ptExtraBold",
            .cascadeList: [fallback],
        ]
        if !mono {
            let weight = 0x7767_6874 // 'wght'
            attributes[.init(rawValue: kCTFontVariationAttribute as String)] = [weight: bold ? 760 : 460]
        }
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

extension Color {
    static let ink = Color(Look.ink), cream = Color(Look.cream), paper = Color(Look.paper)
    static let forest = Color(Look.forest), soft = Color(Look.soft), problem = Color(Look.error)
    static let track = Color(Look.track), pumpkin = Color(Look.pumpkin)
}

extension NfcraftKit.Scene.Ground {
    var color: UIColor {
        switch self {
        case .butter: return Look.butter
        case .sky: return Look.sky
        case .lilac: return Look.lilac
        case .sun: return Look.sun
        case .leaf: return Look.leaf
        case .orange: return Look.orange
        case .pink: return Look.pink
        case .coral: return Look.coral
        }
    }
}

/// Follows the reader's text size without leaving the app's own typefaces.
private struct Voiced: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let voice: Look.Voice
    let points: CGFloat

    func body(content: Content) -> some View {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        content.font(Font(UIFontMetrics.default.scaledFont(for: Look.font(voice, points), compatibleWith: traits)))
    }
}

extension View {
    func voice(_ voice: Look.Voice, _ points: CGFloat) -> some View {
        modifier(Voiced(voice: voice, points: points))
    }
}

/// A line of the app's copy. The words live in Localizable.strings, which
/// ios/tools/strings.py builds from the Android copy and ios/copy.json.
func words(_ key: String, _ arguments: CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    return arguments.isEmpty ? format : String(format: format, locale: .current, arguments: arguments)
}

/// The one filled button a state may have.
struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .voice(.bold, 18)
            .foregroundColor(.cream)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Capsule().fill(Color.forest))
            .opacity(enabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A text button: a full touch target with no box around it.
struct QuietButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .voice(.bold, 16)
            .foregroundColor(.forest)
            .padding(.horizontal, 12)
            .frame(minWidth: 48, minHeight: 48)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.forest.opacity(configuration.isPressed ? 0.13 : 0)))
            .opacity(enabled ? 1 : 0.35)
    }
}

/// The same numbers every time, so the paper is always the same sheet.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64 = 213_215_216

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The hand-cut lower edge of the coloured paper.
struct CutEdge: Shape {
    func path(in b: CGRect) -> Path {
        var random = SeededRandom()
        let bumps = max(8, Int((b.width / 30).rounded()))
        let step = b.width / CGFloat(bumps), base = b.maxY - 9
        return Path { p in
            p.move(to: CGPoint(x: b.minX, y: b.minY))
            p.addLine(to: CGPoint(x: b.maxX, y: b.minY))
            p.addLine(to: CGPoint(x: b.maxX, y: base))
            for i in stride(from: bumps, to: 0, by: -1) {
                let deep = 6 + CGFloat.random(in: 0...2.4, using: &random)
                let lean = CGFloat.random(in: -0.1...0.1, using: &random)
                p.addQuadCurve(to: CGPoint(x: b.minX + CGFloat(i - 1) * step,
                                           y: base + CGFloat.random(in: -0.5...0.5, using: &random)),
                               control: CGPoint(x: b.minX + (CGFloat(i) - 0.5 + lean) * step, y: base + deep * 2))
            }
            p.closeSubpath()
        }
    }
}

/// Coloured paper with a little grain, running on above the screen's edge.
struct Ground: View {
    let color: UIColor

    var body: some View {
        ZStack {
            CutEdge().fill(Color.ink.opacity(0.1)).offset(y: 2.5)
            CutEdge().fill(Color(color))
            Canvas { context, size in
                var random = SeededRandom()
                var dots = Path()
                for _ in 0..<min(1200, Int(size.width * size.height / 160)) {
                    dots.addEllipse(in: CGRect(x: .random(in: 0...max(1, size.width), using: &random),
                                               y: .random(in: 0...max(1, size.height - 12), using: &random),
                                               width: 1.6, height: 1.6))
                }
                context.fill(dots, with: .color(.ink.opacity(0.06)))
            }
        }
        .background(alignment: .top) {
            Color(color).frame(height: 900).offset(y: -899)
        }
        .animation(.easeInOut(duration: 0.22), value: color)
        .accessibilityHidden(true)
    }
}

/// The paper luggage tag that carries the link.
struct TagShape: Shape {
    func path(in b: CGRect) -> Path {
        let cut: CGFloat = 18, r: CGFloat = 14
        return Path { p in
            p.move(to: CGPoint(x: b.minX + cut, y: b.minY))
            p.addLine(to: CGPoint(x: b.maxX - r, y: b.minY))
            p.addQuadCurve(to: CGPoint(x: b.maxX, y: b.minY + r), control: CGPoint(x: b.maxX, y: b.minY))
            p.addLine(to: CGPoint(x: b.maxX, y: b.maxY - r))
            p.addQuadCurve(to: CGPoint(x: b.maxX - r, y: b.maxY), control: CGPoint(x: b.maxX, y: b.maxY))
            p.addLine(to: CGPoint(x: b.minX + cut, y: b.maxY))
            p.addLine(to: CGPoint(x: b.minX, y: b.maxY - cut))
            p.addLine(to: CGPoint(x: b.minX, y: b.minY + cut))
            p.closeSubpath()
            p.addEllipse(in: CGRect(x: b.minX + 13.5, y: b.midY - 5.5, width: 11, height: 11))
        }
    }
}

struct TagPaper: View {
    var body: some View {
        ZStack {
            TagShape().fill(Color.ink.opacity(0.14), style: FillStyle(eoFill: true)).offset(y: 3)
            TagShape().fill(Color.paper, style: FillStyle(eoFill: true))
            GeometryReader { g in
                Circle().stroke(Color.pumpkin, lineWidth: 2.5).frame(width: 14, height: 14)
                    .position(x: 19, y: g.size.height / 2)
            }
        }
        .accessibilityHidden(true)
    }
}
