import SwiftUI
import NfcraftKit

/// The card on screen is the card in your hand.
///
/// It sleeps while it waits, wakes when the iPhone reaches it, and its lantern
/// lights only for a scene that `Scene.isLit` says was proven by a full
/// readback. Drawing may trail the truth; it never leads it. The figures are
/// Android's; the phone is an iPhone, which reads at its top edge.
struct StageView: View {
    let scene: NfcraftKit.Scene
    /// Shapes only. Which link this is; whether it was proven is the scene's to say.
    let face: LinkFace
    /// The host shown on the paper slip that rises from a proven or read card.
    var slip = ""
    var progress: Double = 0
    /// Draws one exact moment; used for the guide and for repeatable pictures.
    var frozen: TimeInterval?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var actor = StageActor()
    @State private var resting = false
    @State private var replays = 0

    private struct Moment: Equatable {
        let scene: NfcraftKit.Scene
        let replays: Int
    }

    var body: some View {
        Color.clear
        .aspectRatio(StageActor.size.width / StageActor.size.height, contentMode: .fit)
        .overlay {
            // The light reaches past the drawing, so the paper under it must too.
            picture.padding(-spill).allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            actor.replay()
            replays += 1
        }
        .accessibilityHidden(true)
        .task(id: Moment(scene: scene, replays: replays)) {
            resting = false
            guard let length = StageActor.length(scene) else { return }
            try? await Task.sleep(nanoseconds: UInt64(length * 1e9))
            if !Task.isCancelled { resting = true }
        }
    }
}

private extension StageView {
    /// Every frame is drawn afresh, so it is no larger and no more frequent than
    /// what is on it needs: only light spreads, and waiting moves slowly.
    var spill: CGFloat { scene.isLit ? 90 : 0 }
    var pace: TimeInterval { scene.isSeeking || scene.isHolding ? 1 / 30 : 1 / 60 }

    var picture: some View {
        TimelineView(.animation(minimumInterval: pace, paused: resting || reduceMotion || frozen != nil)) { timeline in
            Canvas { context, size in
                let time = frozen ?? (reduceMotion ? 60 : nil)
                context.withCGContext { c in
                    c.translateBy(x: spill, y: spill)
                    actor.draw(c, CGSize(width: size.width - 2 * spill, height: size.height - 2 * spill),
                               StageActor.Cue(scene: scene, face: face, slip: slip, progress: progress),
                               now: timeline.date, fixed: time)
                }
            }
        }
    }
}

/// Remembers where the card was, so it moves from there. Times are milliseconds,
/// as in the Android drawing.
private final class StageActor: ObservableObject {
    static let size = CGSize(width: 320, height: 216)
    private static let party = [Look.sun, Look.sky, Look.lilac, Look.pink]

    struct Cue {
        let scene: NfcraftKit.Scene
        let face: LinkFace
        let slip: String
        let progress: Double
    }

    /// Where the card is, whether the phone is here, and the shift of the pair.
    private struct Pose {
        var x: CGFloat, y: CGFloat, turn: CGFloat, scale: CGFloat, phone: CGFloat
        var shift: CGFloat = 0

        func moved(to b: Pose, _ a: CGFloat) -> Pose {
            func mix(_ p: CGFloat, _ q: CGFloat) -> CGFloat { p + (q - p) * a }
            return Pose(x: mix(x, b.x), y: mix(y, b.y), turn: mix(turn, b.turn), scale: mix(scale, b.scale),
                        phone: mix(phone, b.phone), shift: mix(shift, b.shift))
        }
    }

    private var scene: NfcraftKit.Scene?
    private var since = Date()
    private var from: Pose?
    private var now = Pose(x: 0, y: 0, turn: 0, scale: 1, phone: 1)
    private var shown: CGFloat = 0
    private var art = FaceArt(.brand)
    private var fixed = false

    func replay() {
        since = Date()
        from = nil
    }

    /// How long a scene moves, in seconds; nil while a card is on the phone.
    static func length(_ scene: NfcraftKit.Scene) -> TimeInterval? {
        switch scene {
        case .checking, .writing, .proving, .seekWrite, .seekRead, .waitSame: return nil
        case .weak: return 5.2
        default: return 1.4
        }
    }

    func draw(_ c: CGContext, _ size: CGSize, _ cue: Cue, now date: Date, fixed time: TimeInterval?) {
        fixed = time != nil
        if art.face != cue.face { art = FaceArt(cue.face) }
        if scene != cue.scene {
            from = scene == nil ? nil : now
            scene = cue.scene
            since = date
            if cue.scene == .checking || !cue.scene.isHolding && cue.scene.face != .half { shown = 0 }
        }
        let t = CGFloat(time ?? max(0, date.timeIntervalSince(since))) * 1000
        var to = StageActor.pose(cue.scene, t)
        // Once the card arrives there is nothing beside the phone, so the pair moves to the middle.
        if cue.scene.isHolding { to.shift = 50 }
        let glide = ease(span(t, 0, cue.scene.isLit ? 460 : cue.scene.isHolding ? 180 : 320))
        now = from.map { $0.moved(to: to, glide) } ?? to

        let s = min(size.width / StageActor.size.width, size.height / StageActor.size.height)
        c.saveGState()
        c.translateBy(x: (size.width - StageActor.size.width * s) / 2, y: (size.height - StageActor.size.height * s) / 2)
        c.scaleBy(x: s, y: s)
        c.translateBy(x: now.shift, y: 0)
        let aside = cue.scene.ground == .coral
        if now.phone > 0.01 { phone(c, cue.scene, t) }
        if aside { tray(c, front: false) }
        if cue.scene == .written || cue.scene == .finished { rays(c, t) }
        if [.unfamiliar, .hiddenData, .readUnknown].contains(cue.scene) { oddments(c, t) }
        if cue.scene == .waitSame { place(c) }
        card(c, cue, t)
        if cue.scene == .weak { arrow(c, t) }
        if [.readyRead, .seekRead, .readLink].contains(cue.scene) { lens(c) }
        if cue.scene == .unconfirmed { missingLight(c, t) }
        if aside { tray(c, front: true) }
        c.restoreGState()
    }

    private func ease(_ t: CGFloat) -> CGFloat { StageActor.ease(t) }

    private static func ease(_ t: CGFloat) -> CGFloat {
        let left = 1 - max(0, min(1, t))
        return 1 - left * left * left
    }

    private func span(_ t: CGFloat, _ start: CGFloat, _ length: CGFloat) -> CGFloat {
        max(0, min(1, (t - start) / length))
    }

    /// Against the top edge, where an iPhone's reader is.
    private static let touching = Pose(x: 110, y: 58, turn: -6, scale: 0.95, phone: 1)
    private static let beside = Pose(x: 224, y: 132, turn: 9, scale: 0.95, phone: 1)

    private static func pose(_ scene: NfcraftKit.Scene, _ t: CGFloat) -> Pose {
        switch scene {
        case .seekWrite, .seekRead, .waitSame:
            // Shows the gesture for as long as the reader is waiting for it.
            guard t < 50_000 else { return beside }
            let at = (t - 350).truncatingRemainder(dividingBy: 2600)
            let a = at < 0 ? 0 : at < 700 ? ease(at / 700) : at < 1350 ? 1 : 1 - ease((at - 1350) / 650)
            return beside.moved(to: touching, a)
        case .checking, .writing, .proving:
            return touching
        case .weak:
            let shiver = t < 360 ? sin(t / 360 * .pi * 6) * 2 : 0
            return Pose(x: 126 + shiver, y: 50, turn: -1, scale: 0.95, phone: 1)
        case .written, .finished:
            return Pose(x: 160, y: 122, turn: 0, scale: 1.62, phone: 0)
        case .already:
            return Pose(x: 160, y: 122, turn: 0, scale: 1.45, phone: 0)
        case .readLink:
            return Pose(x: 160, y: 124, turn: 0, scale: 1.4, phone: 0)
        case .readBlank, .readUnknown, .unfamiliar, .hiddenData, .otherCard, .tooLong, .protected, .unsupported, .problem:
            return Pose(x: 160, y: 114, turn: -3, scale: 1.35, phone: 0)
        case .partial, .stillPartial, .unconfirmed:
            return Pose(x: 208, y: 116, turn: 10, scale: 1.2, phone: 1)
        case .setAside, .asideChanged:
            return Pose(x: 160, y: 118, turn: 0, scale: 1.2, phone: 0)
        case .noLink, .readyWrite, .readyRead, .noNFC, .moved, .movedReading:
            return beside
        }
    }

    private func phone(_ c: CGContext, _ scene: NfcraftKit.Scene, _ t: CGFloat) {
        c.saveGState()
        c.translateBy(x: 106 - (1 - now.phone) * 220, y: 129)
        c.rotate(by: -6 * .pi / 180)
        c.scaleBy(x: 0.82, y: 0.82)
        if scene != .noNFC { waves(c, scene, t) }
        c.box(-46, -92, 54, 106, 20, UIColor(hex: 0x271F19, alpha: 0.16))
        c.box(-50, -101, 50, 101, 19, UIColor(hex: 0x3A6B5D))
        c.box(-46.5, -98, 47, 98, 17, Look.forest)
        let dark = UIColor(hex: 0x17382F), glass = UIColor(hex: 0x6FA9A0)
        c.box(-41, -92, -1, -52, 12, dark)
        for (x, y) in [(-30, -81), (-30, -63), (-12, -72)] as [(CGFloat, CGFloat)] {
            c.box(x - 7, y - 7, x + 7, y + 7, 7, glass)
            c.box(x - 3, y - 3, x + 3, y + 3, 3, dark)
        }
        c.restoreGState()
    }

    /// The reader's reach, leaving from the top edge.
    private func waves(_ c: CGContext, _ scene: NfcraftKit.Scene, _ t: CGFloat) {
        for i in 0..<3 {
            let r = 16 + CGFloat(i) * 11
            var alpha: CGFloat = 0.75
            if scene.isSeeking && !fixed {
                alpha = 0.3 + 0.7 * max(0, sin(t / 1300 * .pi * 2 - CGFloat(i) * 0.9))
            }
            let arc = CGMutablePath()
            arc.addArc(center: CGPoint(x: 0, y: -100), radius: r, startAngle: 1.17 * .pi, endAngle: 1.83 * .pi, clockwise: false)
            c.stroke(arc, Look.paper.withAlphaComponent(alpha), 3.4, dash: scene == .weak ? [5, 8] : [])
        }
        if scene.isHolding && t < 320 {
            let a = span(t, 60, 260)
            let arc = CGMutablePath()
            arc.addArc(center: CGPoint(x: 0, y: -100), radius: 40 + 26 * a, startAngle: 1.17 * .pi,
                       endAngle: 1.83 * .pi, clockwise: false)
            c.stroke(arc, Look.paper.withAlphaComponent(1 - a), 5)
        }
    }

    private func card(_ c: CGContext, _ cue: Cue, _ t: CGFloat) {
        let scene = cue.scene, lit = scene.isLit
        let light = lit ? ease(span(t, 120, 260)) : 0
        c.saveGState()
        c.translateBy(x: now.x, y: now.y)
        c.rotate(by: now.turn * .pi / 180)
        c.scaleBy(x: now.scale, y: now.scale)
        if lit { glow(c, light) }
        if lit || [.readLink, .readBlank, .tooLong].contains(scene) {
            slip(c, cue, ease(span(t, lit ? 220 : 160, 380)))
        }
        c.saveGState()
        c.translateBy(x: scene.isHolding ? 1 : 2, y: scene.isHolding ? 1.5 : 4)
        c.fill(art.rim, UIColor(hex: 0x271F19, alpha: 0.18))
        c.restoreGState()
        // A die-cut paper border separates the pumpkin from every ground.
        c.stroke(art.rim, Look.paper, 7)
        c.fill(art.rim, blend(Look.pumpkin, UIColor(hex: 0xFFB45C), light))
        for x in [-46, 0, 46] as [CGFloat] {
            let rib = CGMutablePath()
            rib.move(x * 0.92, x == 0 ? art.middle + 3 : -31)
            rib.quad(x * 1.12, 0, x * 0.86, 32)
            c.stroke(rib, UIColor(hex: lit ? 0xFFC988 : 0xE98F35), 1.6)
        }
        features(c, scene, t, light)
        ring(c, cue, t)
        if scene == .protected { band(c, ease(span(t, 160, 240))) }
        c.restoreGState()
    }

    private func glow(_ c: CGContext, _ light: CGFloat) {
        let colors = [UIColor(hex: 0xFFF2A0, alpha: 0.9 * light), UIColor(hex: 0xFFEB7A, alpha: 0.55 * light),
                      UIColor(hex: 0xFFE66B, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.55, 1]) else { return }
        c.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 104, options: [])
    }

    private func features(_ c: CGContext, _ scene: NfcraftKit.Scene, _ t: CGFloat, _ light: CGFloat) {
        func clipped(_ x0: CGFloat, _ x1: CGFloat, _ work: () -> Void) {
            c.saveGState()
            c.clip(to: CGRect(x: x0, y: -50, width: x1 - x0, height: 86))
            work()
            c.restoreGState()
        }
        switch scene.face {
        case .asleep:
            sleeping(c)
        case .half:
            // The rim carries the real fraction; the face only says "half".
            clipped(-57, 0) {
                c.fill(art.eyes, Look.forest)
                c.fill(art.mouth, Look.forest)
            }
            clipped(0, 57) { sleeping(c) }
        case .puzzled:
            clipped(-57, 0) { c.fill(art.eyes, Look.forest) }
            c.saveGState()
            c.translateBy(x: 23, y: -3)
            c.scaleBy(x: 0.68, y: 0.68)
            c.translateBy(x: -23, y: 3)
            clipped(0, 80) { c.fill(art.eyes, Look.forest) }
            c.restoreGState()
            let doubt = CGMutablePath()
            doubt.move(-20, 21)
            doubt.quad(-10, 14, 0, 21)
            doubt.quad(10, 28, 20, 20)
            c.stroke(doubt, Look.forest, 4)
        case .awake, .lit:
            c.fill(art.eyes, Look.forest)
            c.fill(art.mouth, Look.forest)
            if scene.isLit && light > 0 {
                c.fill(art.eyes, Look.light.withAlphaComponent(light))
                c.fill(art.mouth, Look.light.withAlphaComponent(ease(span(t, 210, 220))))
            }
        }
    }

    private func sleeping(_ c: CGContext) {
        let lids = CGMutablePath()
        for side in [-1, 1] as [CGFloat] {
            lids.move(side * 34, -4)
            lids.quad(side * 23, 6, side * 12, -4)
        }
        lids.move(-9, 19)
        lids.quad(0, 22, 9, 19)
        c.stroke(lids, Look.forest, 4)
    }

    /// The paper border is the progress track. A full ring is not yet a light.
    private func ring(_ c: CGContext, _ cue: Cue, _ t: CGFloat) {
        let scene = cue.scene, rim = Path(art.rim)
        func part(_ a: CGFloat, _ b: CGFloat, _ color: UIColor) {
            guard b > a else { return }
            c.stroke(rim.trimmedPath(from: max(0, a), to: min(1, b)).cgPath, color, 4)
        }
        if [.writing, .proving, .unconfirmed].contains(scene) || scene.face == .half {
            let goal = scene == .proving || scene == .unconfirmed ? 1 : CGFloat(cue.progress)
            shown = fixed ? goal : shown + (goal - shown) * 0.35
            if abs(goal - shown) < 0.004 { shown = goal }
            if scene.face == .half { c.stroke(art.rim, Look.forest.withAlphaComponent(0.5), 4, dash: [4, 6]) }
            part(0, shown, Look.forest)
        }
        if [.checking, .weak, .proving].contains(scene) {
            let at = fixed ? 0 : t.truncatingRemainder(dividingBy: 900) / 900
            let color = scene == .proving ? Look.light : Look.forest
            part(at, at + 0.12, color)
            if at > 0.88 { part(0, at - 0.88, color) }
        }
    }

    /// The card inside the sleeve: the icon's own raised paper, with the host on it.
    private func slip(_ c: CGContext, _ cue: Cue, _ a: CGFloat) {
        c.saveGState()
        // A tall crown stands in front of the paper, so the paper rises further.
        c.translateBy(x: 0, y: -36 - art.lift + 20 * (1 - a))
        c.rotate(by: -5 * a * .pi / 180)
        let half: CGFloat = cue.scene == .tooLong ? 74 : 45
        c.box(-half + 1, -19, half + 1, 24, 5, UIColor(hex: 0x271F19, alpha: 0.14))
        c.box(-half, -21, half, 24, 5, Look.paper)
        if !cue.slip.isEmpty && cue.scene != .readBlank {
            StageActor.write(c, cue.slip, x: 0, baseline: -8, size: 9.5, room: half * 2 - 10)
        }
        c.restoreGState()
    }

    /// Centred, shrunk to fit, and shortened only when it would become unreadable.
    private static func write(_ c: CGContext, _ text: String, x: CGFloat, baseline: CGFloat, size: CGFloat, room: CGFloat) {
        func line(_ text: String, _ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: Look.font(.bold, size), .foregroundColor: Look.ink])
        }
        var text = text, size = size
        let width = line(text, size).size().width
        if width > room {
            size = max(6, size * room / width)
            while line(text, size).size().width > room && text.count > 4 { text = text.dropLast(2) + "…" }
        }
        let words = line(text, size)
        UIGraphicsPushContext(c)
        words.draw(at: CGPoint(x: x - words.size().width / 2, y: baseline - Look.font(.bold, size).ascender))
        UIGraphicsPopContext()
    }

    private func band(_ c: CGContext, _ a: CGFloat) {
        c.saveGState()
        c.clip(to: CGRect(x: -62, y: -44, width: 124, height: 88))
        c.translateBy(x: 0, y: 50 * (1 - a))
        c.box(-61, 4, 61, 46, 6, Look.forest)
        c.box(-10, 17, 10, 31, 3, Look.cream)
        let shackle = CGMutablePath()
        shackle.addArc(center: CGPoint(x: 0, y: 16), radius: 6, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        c.stroke(shackle, Look.cream, 3)
        c.restoreGState()
    }

    private func rays(_ c: CGContext, _ t: CGFloat) {
        let a = span(t, 260, 620)
        guard a > 0, a < 1 else { return }
        c.saveGState()
        c.translateBy(x: 160, y: 122)
        for i in 0..<14 {
            c.saveGState()
            c.rotate(by: (CGFloat(i) * 360 / 14 + 8) * .pi / 180)
            c.translateBy(x: 0, y: -(84 + 40 * ease(a)))
            c.box(-3.5, -11, 3.5, 11, 3, StageActor.party[i % 4].withAlphaComponent(1 - a * a))
            c.restoreGState()
        }
        c.restoreGState()
    }

    private func oddments(_ c: CGContext, _ t: CGFloat) {
        func pop(_ x: CGFloat, _ y: CGFloat, _ start: CGFloat, _ work: () -> Void) {
            let a = max(0.001, ease(span(t, start, 260)))
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.scaleBy(x: a, y: a)
            work()
            c.restoreGState()
        }
        pop(74, 66, 120) {
            c.rotate(by: -18 * .pi / 180)
            c.box(-15, -15, 15, 15, 3, Look.sky)
        }
        pop(246, 58, 180) { c.box(-15, -15, 15, 15, 15, Look.pink) }
        pop(256, 172, 240) {
            let squiggle = CGMutablePath()
            squiggle.move(-22, 0)
            squiggle.quad(-12, -18, 0, 0)
            squiggle.quad(12, 18, 22, -2)
            c.stroke(squiggle, Look.forest, 6)
        }
    }

    /// Where the same card belongs.
    private func place(_ c: CGContext) {
        let at = StageActor.touching
        c.saveGState()
        c.translateBy(x: at.x, y: at.y)
        c.rotate(by: at.turn * .pi / 180)
        c.scaleBy(x: at.scale, y: at.scale)
        c.stroke(art.rim, Look.paper, 3, dash: [7, 6])
        c.restoreGState()
    }

    private func arrow(_ c: CGContext, _ t: CGFloat) {
        let push = t < 4800 ? max(0, sin(t / 1200 * .pi * 2)) * 5 : 0
        c.saveGState()
        c.translateBy(x: 214 - push, y: 40 + push)
        c.rotate(by: -32 * .pi / 180)
        let arrow = CGMutablePath()
        arrow.move(30, 0); arrow.line(2, 0)
        arrow.move(13, -10); arrow.line(2, 0); arrow.line(13, 10)
        c.stroke(arrow, Look.ink, 5)
        c.restoreGState()
    }

    private func lens(_ c: CGContext) {
        c.saveGState()
        c.translateBy(x: now.x + 58 * now.scale, y: now.y + 26 * now.scale)
        let handle = CGMutablePath()
        handle.move(15, 15); handle.line(30, 30)
        c.stroke(handle, Look.forest, 8)
        let glass = CGPath(ellipseIn: CGRect(x: -19, y: -19, width: 38, height: 38), transform: nil)
        c.fill(glass, UIColor.white.withAlphaComponent(0.4))
        c.stroke(glass, Look.forest, 5)
        c.restoreGState()
    }

    private func missingLight(_ c: CGContext, _ t: CGFloat) {
        let lamp = CGMutablePath()
        lamp.addArc(center: CGPoint(x: 278, y: 46), radius: 22, startAngle: -.pi / 2,
                    endAngle: -.pi / 2 + 2 * .pi * max(0.001, ease(span(t, 200, 400))), clockwise: false)
        c.stroke(lamp, Look.ink, 3, dash: [7, 6])
        StageActor.write(c, "?", x: 278, baseline: 55, size: 24, room: 40)
    }

    private func tray(_ c: CGContext, front: Bool) {
        if front { c.box(56, 148, 264, 190, 12, Look.forest) } else { c.box(66, 126, 254, 176, 12, UIColor(hex: 0x17382F)) }
    }

    private func blend(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        guard t > 0 else { return a }
        func parts(_ color: UIColor) -> (CGFloat, CGFloat, CGFloat) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return (r, g, b)
        }
        let p = parts(a), q = parts(b)
        return UIColor(red: p.0 + (q.0 - p.0) * t, green: p.1 + (q.1 - p.1) * t, blue: p.2 + (q.2 - p.2) * t, alpha: 1)
    }
}
