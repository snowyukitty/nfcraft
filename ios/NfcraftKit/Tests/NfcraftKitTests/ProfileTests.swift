@testable import NfcraftKit
import XCTest

/// The three supported card types, end to end on simulated cards.
final class ProfileTests: XCTestCase {
    private let link = "https://example.com/portfolio"
    private let other = "https://example.org/another-place-entirely"

    private func present(_ card: SimulatedCard, _ url: String, allowUnknown: Bool = false,
                         recovery: Presentation.RecoveryRecord? = nil,
                         framing: Presentation.FramingChoice = .probe) async -> Presentation.Outcome {
        await Presentation.run(card, .init(destination: url, allowUnknown: allowUnknown, recovery: recovery),
                               framing: framing, pause: noPause)
    }

    /// The table in docs/ANDROID-TAGS.md.
    func testProfileTable() {
        let rows: [(TagProfile, String, String, Int, Int, Int)] = [
            (.ntag213, "0004040201000F03", "E1101200", 144, 0x27, 0x28),
            (.ntag215, "0004040201001103", "E1103E00", 496, 0x7F, 0x82),
            (.ntag216, "0004040201001303", "E1106D00", 872, 0xDD, 0xE2),
        ]
        for (profile, version, cc, bytes, last, locks) in rows {
            XCTAssertEqual(Ndef.hex(profile.version), version)
            XCTAssertEqual(Ndef.hex(profile.cc), cc)
            XCTAssertEqual(profile.capacity, bytes)
            XCTAssertEqual(profile.lastNdefPage, last)
            XCTAssertEqual(profile.dynamicLockPage, locks)
            XCTAssertEqual(TagProfile.identify(profile.version), profile)
            XCTAssertTrue(profile.isSafePage(last, [0, 0, 0, 0]))
            XCTAssertFalse(profile.isSafePage(last + 1, [0, 0, 0, 0]))
            XCTAssertFalse(profile.isSafePage(3, [0, 0, 0, 0]))
        }
        XCTAssertNil(TagProfile.identify([0x00, 0x04, 0x03, 0x01, 0x01, 0x00, 0x0B, 0x03]), "Ultralight EV1")
    }

    func testBlankCardIsWrittenThenRewrittenThenLeftAlone() async {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            let edges = (Array(card.memory[0..<16]), Array(card.memory[(16 + profile.capacity)...]))
            let first = await present(card, link)
            XCTAssertEqual(first.verdict, .written, profile.name)
            XCTAssertTrue(first.receipt.contains("card   " + profile.name))
            XCTAssertEqual(Ndef.decodeArea(card.area), link)
            let second = await present(card, other)
            XCTAssertEqual(second.verdict, .written, profile.name)
            XCTAssertEqual(Ndef.decodeArea(card.area), other)
            let writes = card.writeCommands
            let third = await present(card, other)
            XCTAssertEqual(third.verdict, .alreadyDone, profile.name)
            XCTAssertEqual(card.writeCommands, writes)
            XCTAssertEqual(Array(card.memory[0..<16]), edges.0)
            XCTAssertEqual(Array(card.memory[(16 + profile.capacity)...]), edges.1, "nothing past the NDEF area moves")
        }
    }

    func testNtag213KeepsItsLockControlTlv() async {
        let card = SimulatedCard(.ntag213)
        _ = await present(card, link)
        XCTAssertEqual(Array(card.area.prefix(5)), Ndef.lockTLV)
        XCTAssertFalse(card.writtenPages.contains(4), "page 04 holds only the TLV and is never sent")
        XCTAssertEqual(card.writtenPages.first, 5, "staged first")
        XCTAssertEqual(card.writtenPages.last, 5, "committed last")
    }

    func testNtag213WithoutTheTlvKeepsThePlainLayout() async {
        let card = SimulatedCard(.ntag213)
        card.area = [UInt8](repeating: 0, count: 144)
        let outcome = await present(card, link)
        XCTAssertEqual(outcome.verdict, .written)
        XCTAssertEqual(card.area[0], 0x03)
        XCTAssertEqual(card.writtenPages.last, 4)
    }

    /// 139 ASCII bytes fit a factory NTAG213; one more is refused untouched.
    func testCapacityIsRefusedBeforeAnyWrite() async {
        func url(_ bytes: Int) -> String {
            "https://example.com/" + String(repeating: "a", count: bytes - 20)
        }
        let fits = SimulatedCard(.ntag213)
        let ok = await present(fits, url(139))
        XCTAssertEqual(ok.verdict, .written)
        XCTAssertEqual(fits.writtenPages.max(), 0x27)
        let full = SimulatedCard(.ntag213)
        let refused = await present(full, url(140))
        XCTAssertEqual(refused.verdict, .noDestination)
        XCTAssertEqual(full.writeCommands, 0)
        for profile in [TagProfile.ntag215, .ntag216] {
            let outcome = await present(SimulatedCard(profile), url(200))
            XCTAssertEqual(outcome.verdict, .written, profile.name)
        }
    }

    /// Leave after every possible number of page writes; the next tap finishes.
    func testEveryInterruptedWriteIsFinishedOnTheNextTap() async throws {
        for profile in TagProfile.all {
            let blank = SimulatedCard(profile).area
            let pages = try Ndef.writePlan(link, current: blank, profile: profile).count
            for leave in 1...pages {
                let card = SimulatedCard(profile)
                card.leaveAfterWrites = leave
                let torn = await present(card, link)
                XCTAssertFalse(torn.verdict.isVerifiedWrite)
                XCTAssertNotNil(torn.recovery, "\(profile.name) after \(leave)")
                if leave < pages { XCTAssertNil(Ndef.decodeArea(card.area), "no partial link is visible") }
                card.dead = false
                card.leaveAfterWrites = nil
                let done = await present(card, link, recovery: torn.recovery)
                XCTAssertTrue(done.verdict == .finished || done.verdict == .alreadyDone,
                              "\(profile.name) after \(leave): \(done.verdict)")
                XCTAssertEqual(Ndef.decodeArea(card.area), link)
            }
        }
    }

    func testSmallReadsCoverEachCardExactly() async throws {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            card.refuseFastRead = true
            card.area = (0..<profile.capacity).map { UInt8(truncatingIfNeeded: $0 &* 7) }
            let tag = try await Tag21x.open(card, pause: noPause)
            _ = try await tag.inspect()
            let area = try await tag.readArea()
            XCTAssertEqual(area, card.area, profile.name)
            XCTAssertEqual(tag.readPath, "READ 4p")
        }
    }

    func testProtectedAndForeignCardsAreRefusedOnEveryProfile() async {
        for profile in TagProfile.all {
            let changes: [(SimulatedCard) -> Void] = [
                { $0.memory[10] = 1 },
                { $0.memory[profile.dynamicLockPage * 4] = 1 },
                { $0.memory[$0.configPage * 4 + 3] = 0x04 },
                { $0.memory[14] ^= 0xFF },
                { $0.memory[3] ^= 0xFF },
            ]
            for (i, change) in changes.enumerated() {
                let card = SimulatedCard(profile)
                change(card)
                let outcome = await present(card, link, allowUnknown: true)
                XCTAssertEqual(outcome.verdict, .refused, "\(profile.name) case \(i)")
                XCTAssertEqual(card.writeCommands, 0)
            }
            let foreign = SimulatedCard(profile)
            foreign.area = [UInt8](repeating: 0x5A, count: profile.capacity)
            let outcome = await present(foreign, link)
            XCTAssertEqual(outcome.verdict, .unfamiliarContent, profile.name)
            XCTAssertEqual(foreign.writeCommands, 0)
        }
    }

    /// One supported type replaced by another after a reconnect.
    func testAnotherSupportedCardAfterAReconnectIsNeverWritten() async {
        for exchange in 3...40 {
            let a = SimulatedCard(.ntag213)
            a.leaveAtExchange = exchange
            let b = SimulatedCard(.ntag216)
            b.memory[1] = 0x99
            b.memory[3] = 0x88 ^ b.memory[0] ^ b.memory[1] ^ b.memory[2]
            let outcome = await Presentation.run(Field([a, b]), .init(destination: link), pause: noPause)
            if a.writeCommands > 0 || a.log.contains(where: { $0.hasPrefix("FAST_READ") }) {
                XCTAssertEqual(b.writeCommands, 0, "exchange \(exchange)")
                XCTAssertFalse(outcome.verdict.isVerifiedWrite && !a.dead, "exchange \(exchange)")
            } else if outcome.verdict == .written {
                XCTAssertEqual(Ndef.decodeArea(b.area), link, "B was inspected from scratch, on its own profile")
            }
        }
    }

    func testDataHiddenAfterTheTlvIsNotOverwritten() async {
        let card = SimulatedCard(.ntag213)
        card.memory[16 + 20] = 0x77
        let outcome = await present(card, link)
        XCTAssertEqual(outcome.verdict, .occupiedWriteRegion)
        XCTAssertEqual(card.writeCommands, 0)
    }
}
