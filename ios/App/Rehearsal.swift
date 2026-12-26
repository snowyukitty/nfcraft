#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import NfcraftKit

/// A pretend card and a pretend scanning sheet, for trying the screens in a
/// Simulator, which has no NFC. Compiled out of every build that can reach a
/// phone. It proves the screens, never a card.
@MainActor
enum Rehearsal {
    private static let environment = ProcessInfo.processInfo.environment
    static let reader = RehearsalReader()

    static var wantsGallery: Bool { environment["NFCRAFT_GALLERY"] != nil }

    /// Every run starts from exactly what the environment says.
    static func bench() -> Workbench {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = Store(folder: folder)
        let links = (environment["NFCRAFT_LINKS"] ?? "").split(separator: " ").map(String.init)
        _ = store.save(Saved(link: links.first ?? "", readOnly: environment["NFCRAFT_READ"] != nil, recent: links))
        if environment["NFCRAFT_STORE"] == "stuck" {
            try? FileManager.default.setAttributes([.posixPermissions: 0o500],
                                                   ofItemAtPath: folder.appendingPathComponent("nfcraft").path)
        }
        reader.isAvailable = environment["NFCRAFT_CARD"] != "none"
        reader.cards = (environment["NFCRAFT_CARD"] ?? "blank").split(separator: " ").map { PretendCard(String($0)) }
        reader.pace = environment["NFCRAFT_PACE"].flatMap(Double.init) ?? 1
        return Workbench(reader: reader, store: store)
    }
}

@MainActor
final class RehearsalReader: ObservableObject, CardReader {
    weak var delegate: CardReaderDelegate?
    var isAvailable = true
    var pace = 1.0
    /// One for each time the reader looks; the last one stays.
    var cards: [PretendCard] = []
    @Published private(set) var message: String?
    @Published private(set) var good: Bool?
    /// Each sheet has its own number, so nothing late from one reaches the next.
    private var sheet = 0

    func start(_ message: String) {
        sheet += 1
        good = nil
        self.message = message
        look()
    }

    func say(_ message: String) { if self.message != nil { self.message = message } }

    func lookAgain(_ message: String) {
        say(message)
        look()
    }

    func close(_ message: String, good: Bool) {
        self.message = message
        self.good = good
        let sheet = sheet
        Task {
            try? await Task.sleep(nanoseconds: UInt64(700_000_000 * pace))
            guard sheet == self.sheet else { return }
            self.message = nil
            delegate?.readerEnded(.closed)
        }
    }

    func cancel() {
        sheet += 1
        message = nil
        delegate?.readerEnded(.closed)
    }

    private func look() {
        let sheet = sheet
        // Taken now, so a quick Cancel cannot leave it for the next sheet.
        guard let card = cards.first else { return }
        if cards.count > 1 { cards.removeFirst() }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(1_600_000_000 * pace))
            guard sheet == self.sheet, good == nil, card.kind != "never" else { return }
            if card.kind == "payment" { delegate?.readerFoundForeignCard() } else {
                card.pace = pace
                delegate?.readerFound(uid: card.uid, link: card)
            }
        }
    }
}

/// Just enough of an NTAG21x for the real NfcraftKit to work on.
final class PretendCard: Type2Link {
    /// Cards of one number are one card, so what was written on it stays.
    private static var memories: [UInt8: [UInt8]] = [:]

    let kind: String
    private let profile: TagProfile
    private let number: UInt8
    private var gone = false
    private var writes = 0
    var pace = 1.0
    let maxResponseBytes: Int? = nil

    private var memory: [UInt8] {
        get { PretendCard.memories[number]! }
        set { PretendCard.memories[number] = newValue }
    }

    /// `kind[:number[:213|215|216]]`
    init(_ text: String) {
        let parts = text.split(separator: ":").map(String.init)
        kind = parts[0]
        number = parts.count > 1 ? UInt8(parts[1]) ?? 1 : 1
        profile = parts.count > 2 ? (parts[2] == "213" ? .ntag213 : parts[2] == "216" ? .ntag216 : .ntag215) : .ntag215
        guard PretendCard.memories[number] == nil else { return }
        var m = [UInt8](repeating: 0, count: (profile.dynamicLockPage + 5) * 4)
        var head: [UInt8] = [0x04, number, 0x22, 0, 0x33, 0x44, 0x55, 0x66, 0, 0, 0, 0] + profile.cc
        head[3] = 0x88 ^ head[0] ^ head[1] ^ head[2]
        head[8] = head[4] ^ head[5] ^ head[6] ^ head[7]
        if kind == "locked" { head[10] = 0x0F }
        m.replaceSubrange(0..<16, with: head)
        m.replaceSubrange(16..<19, with: [0x03, 0x00, 0xFE])
        if kind == "foreign" { m.replaceSubrange(16..<24, with: [0x03, 0x04, 0xD8, 0, 0, 0, 0xFE, 0]) }
        if kind == "linked", let area = try? Ndef.encodeArea("https://example.org/hello", profile: profile) {
            m.replaceSubrange(16..<(16 + area.count), with: area)
        }
        m[(profile.dynamicLockPage + 1) * 4 + 3] = 0xFF
        PretendCard.memories[number] = m
    }

    var uid: [UInt8] { Array(memory[0..<3] + memory[4..<8]) }

    func connect() async throws { if gone || kind == "slips" { throw LinkError("Pretend card is gone.") } }
    func disconnect() async {}

    func transceive(_ command: [UInt8]) async throws -> [UInt8] {
        try? await Task.sleep(nanoseconds: UInt64(45_000_000 * pace))
        if gone || kind == "slips" { throw LinkError("Pretend card is gone.") }
        switch command[0] {
        case 0x60: return profile.version
        case 0x30: return (0..<16).map { memory[(Int(command[1]) * 4 + $0) % memory.count] }
        case 0x3A: return Array(memory[(Int(command[1]) * 4)..<((Int(command[2]) + 1) * 4)])
        case 0xA2:
            writes += 1
            if kind == "torn" && writes == 5 {
                gone = true
                throw LinkError("Pretend card is gone.")
            }
            let at = Int(command[1]) * 4
            memory.replaceSubrange(at..<(at + 4), with: command[2..<6])
            // A card that says yes and quietly spoils something else.
            if kind == "faulty" { memory[16 + profile.capacity - 4] = 0x01 }
            return [0x0A]
        default: throw LinkError("Unexpected command.")
        }
    }
}

/// Covers as much of the screen as the system's own sheet does.
struct RehearsalSheet: View {
    @ObservedObject var reader = Rehearsal.reader

    var body: some View {
        if let message = reader.message {
            VStack(spacing: 14) {
                Text("SIMULATED READER").font(.caption.weight(.semibold)).foregroundColor(Color(white: 0.4))
                Image(systemName: reader.good == nil ? "iphone.radiowaves.left.and.right"
                      : reader.good == true ? "checkmark.circle" : "exclamationmark.circle")
                    .font(.system(size: 64, weight: .light)).foregroundColor(.blue).frame(height: 110)
                Text(message).multilineTextAlignment(.center).foregroundColor(.black)
                Button("Cancel") { reader.cancel() }.buttonStyle(.bordered)
            }
            .padding(24).frame(maxWidth: .infinity).frame(height: 350)
            .background(RoundedRectangle(cornerRadius: 36).fill(.white))
            .padding(8)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
        }
    }
}

/// Every scene at rest on one page, to be looked at together.
struct Gallery: View {
    var body: some View {
        let link = "https://example.com/portfolio"
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
                ForEach(NfcraftKit.Scene.allCases, id: \.self) { scene in
                    StageView(scene: scene, face: LinkFace(link: scene.ground == .orange ? nil : link),
                              slip: "example.com", progress: 0.45, frozen: 60)
                        .padding(4).background(Color(scene.ground.color))
                        .overlay(alignment: .topLeading) { Text(scene.rawValue).font(.system(size: 7)) }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 12)) {
                ForEach(0..<LinkFace.count, id: \.self) { number in
                    Canvas { context, size in
                        context.withCGContext {
                            FaceArt(LinkFace(number: number)).draw($0, x: size.width / 2, y: 16, width: 26, lit: false)
                        }
                    }
                    .frame(height: 28)
                }
            }
            Canvas { context, size in
                context.withCGContext { c in
                    c.scaleBy(x: size.width / 595, y: size.width / 595)
                    LabelPrinter.draw(c, CGRect(x: 0, y: 0, width: 595, height: 842),
                                      [link, "https://example.org", "https://garden.example.net/plants/tomato-seedlings/watering-guide?from=card",
                                       "https://a-rather-long-name.workshop.example.com/", "https://example.com/menu"], page: 0)
                }
            }
            .aspectRatio(595 / 842, contentMode: .fit).background(.white)
        }
    }
}
#endif
