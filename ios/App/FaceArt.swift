import SwiftUI
import NfcraftKit

/// One face cut out of paper, around (0, 0), 114 by 72 units: the same shapes,
/// number for number, as the Android `FaceArt.java`. People match printed
/// labels by them, so both must change together or not at all.
struct FaceArt {
    /// Half the width, and the room above the middle that the tallest crown needs.
    static let half: CGFloat = 57, top: CGFloat = 50, bottom: CGFloat = 36

    let face: LinkFace
    /// The outline, starting at the middle of the crown, for the progress ring.
    let rim: CGPath
    let eyes: CGPath
    let mouth: CGPath

    init(_ face: LinkFace) {
        self.face = face
        let rim = CGMutablePath()
        rim.move(0, FaceArt.middle(face.crown))
        FaceArt.edge(rim, face.crown, 1)
        rim.line(57, 17); rim.quad(57, 36, 38, 36)
        rim.line(-38, 36); rim.quad(-57, 36, -57, 17)
        FaceArt.edge(rim, face.crown, -1)
        rim.closeSubpath()
        self.rim = rim
        let eyes = CGMutablePath()
        FaceArt.eye(eyes, face.eyes, -1)
        FaceArt.eye(eyes, face.eyes, 1)
        self.eyes = eyes
        mouth = FaceArt.mouth(face.mouth)
    }

    /// How much higher a slip of paper must rise for its text to clear this crown.
    var lift: CGFloat { face.crown == 2 ? 13 : face.crown == 3 ? 15 : 0 }
    var middle: CGFloat { FaceArt.middle(face.crown) }

    private static func middle(_ crown: Int) -> CGFloat {
        crown == 1 ? -19 : crown == 2 ? -48 : -36
    }

    /// The top edge: outwards from the middle on the right, back to it on the left.
    private static func edge(_ p: CGMutablePath, _ crown: Int, _ side: CGFloat) {
        let points: [(CGFloat, CGFloat)]
        switch crown {
        case 1: points = [(23, -36), (57, -36)]                 // one deep notch
        case 2: points = [(9, -48), (9, -36), (57, -36)]        // a stalk
        case 3: points = [(20, -36), (38, -50), (57, -36)]      // two ears
        default: points = [(17, -25), (28.5, -36), (57, -36)]   // two notches
        }
        for (x, y) in side > 0 ? points : points.reversed() { p.line(side * x, y) }
    }

    private static func eye(_ p: CGMutablePath, _ kind: Int, _ s: CGFloat) {
        switch kind {
        case 1: // round
            p.addEllipse(in: CGRect(x: s * 23 - 12, y: -15, width: 24, height: 24))
        case 2: // tall
            p.addRoundedRect(in: CGRect(x: s * 21 - 6.5, y: -17, width: 13, height: 27), cornerWidth: 6.5, cornerHeight: 6.5)
        case 3: // smiling
            p.move(s * 9, 6)
            p.cubic(s * 9, -20, s * 39, -20, s * 39, 6)
            p.line(s * 31, 6)
            p.cubic(s * 31, -8, s * 17, -8, s * 17, 6)
            p.closeSubpath()
        case 4: // tent
            p.move(s * 24, -18); p.line(s * 40, 8); p.line(s * 8, 8)
            p.closeSubpath()
        case 5: // star
            p.move(s * 23, -20)
            p.quad(s * 25, -6, s * 39, -4)
            p.quad(s * 25, -2, s * 23, 12)
            p.quad(s * 21, -2, s * 7, -4)
            p.quad(s * 21, -6, s * 23, -20)
            p.closeSubpath()
        default:
            p.move(s * 40, -14); p.line(s * 6, -14); p.line(s * 11.5, 8); p.line(s * 40, 8)
            p.closeSubpath()
        }
    }

    private static func mouth(_ kind: Int) -> CGPath {
        let p = CGMutablePath()
        switch kind {
        case 1: // singing
            p.addEllipse(in: CGRect(x: -8, y: 13, width: 16, height: 17))
            return p
        case 2: // crescent
            p.move(-32, 13); p.quad(0, 45, 32, 13); p.quad(0, 28, -32, 13)
        case 3: // one tooth
            p.move(-28.5, 14)
            p.line(-7, 14); p.line(-7, 22); p.line(7, 22); p.line(7, 14); p.line(28.5, 14)
            p.quad(24, 30, 0, 30)
            p.quad(-24, 30, -28.5, 14)
        case 4: // cat
            p.move(-23, 15); p.line(23, 15)
            p.cubic(23, 32, 1, 32, 0, 20)
            p.cubic(-1, 32, -23, 32, -23, 15)
        default:
            p.move(-28.5, 16); p.line(28.5, 16)
            p.quad(23, 28, 0, 28)
            p.quad(-23, 28, -28.5, 16)
        }
        p.closeSubpath()
        return p
    }

    /// Small and flat. Lit is only for cards proven in this session; everywhere else is dark.
    func draw(_ c: CGContext, x: CGFloat, y: CGFloat, width: CGFloat, lit: Bool) {
        let s = width / (2 * FaceArt.half)
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.scaleBy(x: s, y: s)
        // Small lights need a deeper paper around them to be seen.
        c.fill(rim, lit ? UIColor(hex: 0xD9701A) : Look.pumpkin)
        c.fill(eyes, lit ? Look.light : Look.forest)
        c.fill(mouth, lit ? Look.light : Look.forest)
        c.restoreGState()
    }
}

/// The unlit face beside a link.
struct FacePicture: View {
    let link: String
    let width: CGFloat

    var body: some View {
        Canvas { context, size in
            context.withCGContext { c in
                FaceArt(LinkFace(link: link)).draw(c, x: size.width / 2, y: size.width / 2 * FaceArt.top / FaceArt.half,
                                                   width: size.width, lit: false)
            }
        }
        .frame(width: width, height: width * (FaceArt.top + FaceArt.bottom) / (2 * FaceArt.half))
        .accessibilityHidden(true)
    }
}

/// One lantern for each distinct card proven in this session; ten become one large one.
struct LanternString: View {
    /// The face of each finished card, oldest first.
    let faces: [LinkFace]

    var body: some View {
        Canvas { context, size in
            context.withCGContext { c in draw(c, size.width) }
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }

    private func draw(_ c: CGContext, _ width: CGFloat) {
        let cord = CGMutablePath()
        cord.move(0, 5)
        cord.quad(width / 2, 15, width, 5)
        c.stroke(cord, Look.forest, 2)
        let tens = min(faces.count / 10, 5), ones = faces.count % 10
        let slots = tens + ones
        guard slots > 0 else { return }
        // A few hang large; a long evening's work moves closer together.
        let size: CGFloat = slots <= 6 ? 1.3 : 1
        let step = min(33 * size, (width - 33) / CGFloat(slots))
        var x = (width - step * CGFloat(slots - 1)) / 2
        for i in 0..<slots {
            let at = x / width, y = 5 + 20 * at * (1 - at)
            // Ten together are only a count; each single one is a card with its own face.
            let ten = i < tens
            let face = ten ? LinkFace.brand : faces[faces.count - ones + i - tens]
            let wide: CGFloat = (ten ? 32 : 26) * size
            FaceArt(face).draw(c, x: x, y: y + wide * 0.42, width: wide, lit: true)
            x += step
        }
    }
}

// Short names, so the numbers above read like the drawing they are.
extension CGMutablePath {
    func move(_ x: CGFloat, _ y: CGFloat) { move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { addLine(to: CGPoint(x: x, y: y)) }
    func quad(_ cx: CGFloat, _ cy: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
    }
    func cubic(_ ax: CGFloat, _ ay: CGFloat, _ bx: CGFloat, _ by: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
    }
}

extension CGContext {
    func fill(_ path: CGPath, _ color: UIColor) {
        addPath(path)
        setFillColor(color.cgColor)
        fillPath()
    }

    func stroke(_ path: CGPath, _ color: UIColor, _ width: CGFloat, dash: [CGFloat] = [], phase: CGFloat = 0) {
        addPath(path)
        setStrokeColor(color.cgColor)
        setLineWidth(width)
        setLineCap(.round)
        setLineJoin(.round)
        setLineDash(phase: phase, lengths: dash)
        strokePath()
    }

    func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ r: CGFloat, _ color: UIColor) {
        fill(CGPath(roundedRect: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0),
                    cornerWidth: r, cornerHeight: r, transform: nil), color)
    }
}
