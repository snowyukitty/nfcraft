import UIKit
import NfcraftKit

/// A sheet of labels to cut out and stick on finished cards.
///
/// A label says which link a card is for. It carries no check mark, no card ID
/// and no light, because paper cannot know what a card holds.
final class LabelPrinter: UIPrintPageRenderer {
    private let links: [String]

    init(_ links: [String]) {
        self.links = links
        super.init()
    }

    /// Hands back the name of a problem to show, or nil once printing is over.
    @MainActor
    static func print(_ links: [String], done: @escaping (String?) -> Void) {
        guard UIPrintInteractionController.isPrintingAvailable, !links.isEmpty else { return done("labels_unavailable") }
        let sheet = LabelPrinter(links)
        let job = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = "nfcraft labels"
        job.printInfo = info
        job.printPageRenderer = sheet
        let shown = job.present(animated: true) { job, _, error in
            job.printPageRenderer = nil
            done(error == nil ? nil : "labels_unavailable")
        }
        if !shown { done("labels_unavailable") }
    }

    private var perPage: Int { Labels.columns(printableRect.width) * Labels.rows(printableRect.height) }

    override var numberOfPages: Int {
        guard perPage > 0 else { return 1 }
        return (Labels.places(links, perPage: perPage).count + perPage - 1) / perPage
    }

    override func drawPage(at index: Int, in printableRect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        LabelPrinter.draw(c, self.printableRect, links, page: index)
    }

    /// Draws one page in points, so a label has its real size on any paper.
    static func draw(_ c: CGContext, _ area: CGRect, _ links: [String], page: Int) {
        // Text goes to UIKit's current context, which is not always this one.
        UIGraphicsPushContext(c)
        defer { UIGraphicsPopContext() }
        let columns = Labels.columns(area.width), rows = Labels.rows(area.height), perPage = columns * rows
        guard perPage > 0 else {
            NSAttributedString(string: words("labels_paper"), attributes: [.font: Look.font(.bold, 9)])
                .draw(in: area.insetBy(dx: 4, dy: 4))
            return
        }
        let places = Labels.places(links, perPage: perPage).dropFirst(page * perPage).prefix(perPage)
        let left = area.midX - CGFloat(columns) * Labels.width / 2, top = area.midY - CGFloat(rows) * Labels.height / 2
        for (i, link) in places.enumerated() {
            let box = CGRect(x: left + CGFloat(i % columns) * Labels.width, y: top + CGFloat(i / columns) * Labels.height,
                             width: Labels.width, height: Labels.height)
            label(c, box, link)
            // Neighbours share a line, so one cut separates two labels.
            c.stroke(CGPath(rect: box, transform: nil), UIColor(hex: 0xB0A79C), 0.5, dash: [3, 3])
        }
    }

    private static func label(_ c: CGContext, _ box: CGRect, _ link: String) {
        let face = 23 * Labels.mm, pad = 3.5 * Labels.mm
        let own = LinkFace(link: link)
        FaceArt(own).draw(c, x: box.minX + pad + face / 2, y: box.midY + (own.crown > 1 ? Labels.mm : 0),
                          width: face, lit: false)
        let at = box.minX + pad + face + 3 * Labels.mm, room = box.maxX - pad - at
        let path = Labels.lines(Labels.path(of: link))
        let host = LinkInput.host(link)
        let size = max(7, min(12, 12 * room / width(host, Look.font(.bold, 12))))
        let middle = box.midY + (path.isEmpty ? size * 0.35 : path.count == 1 ? -1 : -5)
        write(host, Look.font(.bold, size), Look.ink, at, middle, room)
        for (i, line) in path.enumerated() {
            write(line, Look.font(.mono, 7), Look.soft, at, middle + 11 + CGFloat(i) * 9, room)
        }
    }

    private static func width(_ text: String, _ font: UIFont) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    /// Shortened in the middle: both ends of an address can be what differs.
    private static func write(_ text: String, _ font: UIFont, _ color: UIColor, _ x: CGFloat, _ baseline: CGFloat,
                              _ room: CGFloat) {
        var shown = text, keep = text.count
        while keep > 2 && width(shown, font) > room {
            keep -= 1
            shown = text.prefix(keep / 2) + "…" + text.suffix(keep - keep / 2)
        }
        NSAttributedString(string: shown, attributes: [.font: font, .foregroundColor: color])
            .draw(at: CGPoint(x: x, y: baseline - font.ascender))
    }
}
