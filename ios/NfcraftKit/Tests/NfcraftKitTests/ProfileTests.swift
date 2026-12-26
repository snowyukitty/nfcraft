@testable import NfcraftKit
import XCTest

/// The three supported card types, end to end on simulated cards.
final class ProfileTests: XCTestCase {
    private let link = "https://example.com/portfolio"
    private let other = "https://example.org/another-place-entirely"

    private func present(_ card: SimulatedCard, _ url: String, replacing: Bool = false,
                         recovery: Presentation.RecoveryRecord? = nil,
                         framing: Presentation.FramingChoice = .probe) async -> Presentation.Outcome {
        await Presentation.run(card, .init(destination: url, purpose: replacing ? .replace(card.permit) : .anyCard, recovery: recovery),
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
        XCTAssertEqual(refused.verdict, .tooLong)
        XCTAssertEqual(refused.needed, 148)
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
                let outcome = await present(card, link, replacing: true)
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

    /// One supported type replaced by another at every point of a presentation.
    func testAnotherSupportedCardAfterAReconnectIsNeverWritten() async {
        let whole = SimulatedCard(.ntag213)
        _ = await Presentation.run(whole, .init(destination: link), pause: noPause)
        for exchange in 1...whole.exchanges {
            let a = SimulatedCard(.ntag213)
            a.leaveAtExchange = exchange
            let b = SimulatedCard(.ntag216)
            b.memory[1] = 0x99
            b.memory[3] = 0x88 ^ b.memory[0] ^ b.memory[1] ^ b.memory[2]
            let outcome = await Presentation.run(Field([a, b]), .init(destination: link), pause: noPause)
            if exchange <= 3 {
                // A never finished its inspection, so B is a fresh start.
                XCTAssertEqual(outcome.verdict, .written, "exchange \(exchange)")
                XCTAssertTrue(outcome.receipt.contains("card   NTAG216"))
                XCTAssertEqual(Ndef.decodeArea(b.area), link)
            } else {
                XCTAssertEqual(b.writeCommands, 0, "exchange \(exchange)")
                XCTAssertFalse(outcome.verdict.isVerifiedWrite, "exchange \(exchange)")
            }
        }
    }

    /// Permission to replace foreign content ends when the card refuses.
    func testARefusedFirstPageLeavesNoPermissionBehind() async {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            card.area = [UInt8](repeating: 0x5A, count: profile.capacity)
            card.nakWrites = 0x00
            card.nakBudget = .max
            let refused = await present(card, link, replacing: true)
            XCTAssertEqual(refused.verdict, .writeInterrupted)
            XCTAssertNil(refused.recovery, "nothing changed, so there is nothing to finish")
            card.nakWrites = nil
            let writes = card.writeCommands
            let next = await present(card, link, recovery: refused.recovery)
            XCTAssertEqual(next.verdict, .unfamiliarContent, profile.name)
            XCTAssertEqual(card.writeCommands, writes)
        }
    }

    /// The first WRITE vanishes, the page reads back unchanged, and the retry is refused.
    func testALostThenRefusedPageLeavesNoPermissionBehind() async {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            card.area = [UInt8](repeating: 0x5A, count: profile.capacity)
            card.loseWrites = 1
            card.nakWrites = 0x00
            card.nakBudget = .max
            let refused = await present(card, link, replacing: true)
            XCTAssertEqual(refused.verdict, .writeInterrupted)
            XCTAssertEqual(card.writeCommands, 2)
            XCTAssertNil(refused.recovery, profile.name)
        }
    }

    /// Going back to the link a card still holds is not damage.
    func testARecordForAnotherLinkDoesNotCondemnTheCard() async {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            _ = await present(card, link)
            let intact = card.area
            card.loseWrites = 1
            card.leaveAtExchange = card.exchanges + 1 + 3 + (profile.capacity + 63) / 64 + 1
            let lost = await present(card, other)
            XCTAssertEqual(lost.verdict, .writeInterrupted, profile.name)
            XCTAssertEqual(lost.recovery?.target, other)
            XCTAssertEqual(card.area, intact)
            card.dead = false
            card.leaveAtExchange = nil
            let back = await present(card, link, recovery: lost.recovery)
            XCTAssertEqual(back.verdict, .alreadyDone, profile.name)
            XCTAssertNil(back.recovery)
        }
    }

    /// The link decodes, but a byte far behind it was damaged on the way.
    func testADamagedTailIsNotCalledDone() async throws {
        for profile in TagProfile.all {
            let card = SimulatedCard(profile)
            card.leaveAfterAcks = try Ndef.writePlan(link, current: card.area, profile: profile).count
            let lost = await present(card, link)
            XCTAssertEqual(lost.verdict, .notConfirmed, profile.name)
            card.dead = false
            card.leaveAfterAcks = nil
            card.memory[16 + profile.capacity - 1] = 0x5A
            let next = await present(card, link, recovery: lost.recovery)
            XCTAssertEqual(next.verdict, .readbackDiffers, profile.name)
            XCTAssertEqual(next.recovery?.distrusted, true)
            card.memory[16 + profile.capacity - 1] = 0
            let again = await present(card, link, recovery: next.recovery)
            XCTAssertEqual(again.verdict, .readbackDiffers, "a failed proof is remembered")
        }
    }

    func testAnUnexplainedWriteAnswerStopsBeforeTheBody() async {
        for odd: [UInt8] in [[0x0A, 0x00], [0x1A], [0xFA]] {
            let card = SimulatedCard(.ntag213)
            _ = await present(card, link)
            card.log = []
            card.oddWriteAnswer = odd
            let outcome = await present(card, other)
            XCTAssertFalse(outcome.verdict.isVerifiedWrite)
            XCTAssertEqual(card.log.filter { $0.hasPrefix("WRITE") }, ["WRITE 5"], "only the staged page was tried")
            XCTAssertEqual(Ndef.decodeArea(card.area), link)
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
