@testable import NfcraftKit
import XCTest

/// What the screens rely on: faces, tidy links, moved links, labels and scenes.
final class AppRulesTests: XCTestCase {
    private let link = "https://example.com/portfolio"

    // MARK: Faces

    /// Fixed numbers, shared with Android and printed on people's labels.
    func testTheFaceMappingNeverChanges() {
        XCTAssertEqual(LinkFace(link: "https://example.com/portfolio").number, 45)
        XCTAssertEqual(LinkFace(link: "https://example.com/").number, 53)
        XCTAssertEqual(LinkFace(link: "https://example.org/a?b=c").number, 106)
    }

    func testSHA256() {
        XCTAssertEqual(Ndef.hex(SHA256.hash([])), "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855")
        XCTAssertEqual(Ndef.hex(SHA256.hash(Array("abc".utf8))),
                       "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD")
        let two = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        XCTAssertEqual(Ndef.hex(SHA256.hash(Array(two.utf8))),
                       "248D6A61D20638B8E5C026930C3E6039A33CE45964FF2167F6ECEDD419DB06C1")
    }

    func testSameAddressSameFaceAndEverythingElseCounts() {
        let home = LinkFace(link: "https://example.com")
        XCTAssertEqual(home, LinkFace(link: "https://EXAMPLE.com/"))
        XCTAssertEqual(home, LinkFace(link: "https://example.com:443"))
        XCTAssertEqual(LinkFace(link: "https://example.com/?a=1"), LinkFace(link: "https://example.com?a=1"))
        XCTAssertEqual(Set(["a", "A", "a?utm_source=x"].map { LinkFace(link: "https://example.com/" + $0) }).count, 3)
        for none in [nil, "", "http://example.com", "text"] { XCTAssertEqual(LinkFace(link: none), .brand) }
        let seen = Set((0..<5000).map { LinkFace(link: "https://example.com/\($0)").number })
        XCTAssertEqual(seen, Set(1..<LinkFace.count))
    }

    // MARK: Typed and pasted links

    func testTidyingNeverChangesWhereALinkLeads() {
        let same = [
            ("example.com", "https://example.com"),
            ("  example.com/a?b=c ", "https://example.com/a?b=c"),
            ("HTTPS://example.com/A", "https://example.com/A"),
            ("https://example.com/%E4%B8%AD", "https://example.com/%E4%B8%AD"),
            ("https://example.com/中文", "https://example.com/%E4%B8%AD%E6%96%87"),
            ("https://例え.テスト/", "https://xn--r8jz45g.xn--zckzah/"),
            ("https://bücher.example/ü", "https://xn--bcher-kva.example/%C3%BC"),
            ("https://BÜCHER.example", "https://xn--bcher-kva.example"),
            ("https://例え。テスト", "https://xn--r8jz45g.xn--zckzah"),
            ("中文.com", "https://xn--fiq228c.com"),
        ]
        for (typed, tidy) in same {
            XCTAssertEqual(LinkInput.tidy(typed), tidy)
            XCTAssertNil(Ndef.problem(LinkInput.tidy(typed)), typed)
        }
        for refused in ["", "hello", "http://example.com", "javascript:alert(1)", "a b.com", "me@example.com",
                        "https://example.com/#x", "https://user:pw@example.com", "1.2.3.4x y", "ftp://example.com",
                        "https://straße.example", "https://🎃.example", "https://a\u{200D}b.example"] {
            XCTAssertNotNil(Ndef.problem(LinkInput.tidy(refused)), refused)
        }
        XCTAssertEqual(LinkInput.host("https://example.com:8443/a"), "example.com:8443")
        XCTAssertEqual(LinkInput.host("https://example.com?x"), "example.com")
        XCTAssertEqual(LinkInput.host("nope"), "")
    }

    func testLinkProblemsAreNamed() {
        let cases: [(String, Ndef.LinkProblem)] = [
            ("", .empty), ("https://é.com", .notASCII), ("https://a.com/" + String(repeating: "a", count: 200), .tooLong),
            ("https://a.com/\\", .backslash), ("http://a.com", .notHTTPS), ("https://a.com/#b", .fragment),
            ("https://me@a.com", .login), ("https://a.com:x", .port), ("https://-a.com", .host),
        ]
        for (value, problem) in cases { XCTAssertEqual(Ndef.problem(value), problem, value) }
        XCTAssertEqual(Set(cases.map(\.1)).count, Ndef.LinkProblem.allCases.count)
    }

    func testWhichCardsALinkFits() throws {
        for bytes in [30, 138, 139, 140, 200] {
            let url = "https://example.com/" + String(repeating: "a", count: bytes - 20)
            for profile in TagProfile.all {
                XCTAssertEqual(Ndef.fits(url, profile), (try? Ndef.encodeArea(url, profile: profile)) != nil,
                               "\(bytes) \(profile.name)")
            }
        }
    }

    // MARK: Moving links

    func testMovedLinksAreAllOrNothing() throws {
        XCTAssertEqual(try LinkTransfer.merge([link], "https://a.com\r\n\r\n https://b.com \n\(link)"),
                       [link, "https://a.com", "https://b.com"])
        func refusal(_ existing: [String], _ text: String) -> LinkTransfer.Refused? {
            do { _ = try LinkTransfer.merge(existing, text); return nil } catch { return error as? LinkTransfer.Refused }
        }
        let ten = (0..<10).map { "https://example.com/\($0)" }
        XCTAssertEqual(refusal([], " \n "), .nothing)
        XCTAssertEqual(refusal([], "https://a.com\nnope"), .badLine(2))
        XCTAssertEqual(refusal([], "https://a.com\u{0}"), .control)
        XCTAssertEqual(refusal([], (ten + [link]).joined(separator: "\n")), .tooMuch)
        XCTAssertEqual(refusal([], String(repeating: "a", count: 4097)), .tooMuch)
        XCTAssertEqual(refusal(ten, link), .full)
        XCTAssertEqual(try LinkTransfer.merge([], LinkTransfer.export(ten)), ten)
    }

    // MARK: Labels

    func testASheetIsFilledFairlyAndNeverDropsALink() {
        XCTAssertEqual([Labels.columns(595), Labels.rows(842), Labels.columns(612), Labels.rows(792)], [3, 8, 3, 7])
        XCTAssertEqual(Labels.columns(20), 0)
        for n in 1...10 {
            for cells in [1, 2, 3, 7, 21, 24] {
                let links = (0..<n).map { "https://example.com/\($0)" }
                let places = Labels.places(links, perPage: cells)
                XCTAssertEqual(Set(places), Set(links))
                XCTAssertEqual(places.count, max(n, cells))
                let copies = links.map { link in places.filter { $0 == link }.count }
                XCTAssertLessThanOrEqual(copies.max()! - copies.min()!, 1)
            }
        }
        XCTAssertTrue(Labels.places([link], perPage: 0).isEmpty)
    }

    func testALabelShowsThePathButNeverTheQuery() {
        XCTAssertEqual(Labels.path(of: "https://example.com/a?token=secret"), "/a?…")
        XCTAssertEqual(Labels.path(of: "https://example.com/?token=secret"), "?…")
        XCTAssertEqual(Labels.path(of: "https://example.com/"), "")
        XCTAssertEqual(Labels.path(of: "https://example.com"), "")
        let long = "/" + String(repeating: "a", count: 30) + String(repeating: "z", count: 30)
        XCTAssertEqual(Labels.lines(long).map(\.count), [18, 18])
        XCTAssertTrue(Labels.lines(long).joined().hasSuffix("zzz"))
    }

    // MARK: Permission to replace

    private func present(_ card: SimulatedCard, _ request: Presentation.Request,
                         watch: Presentation.Watch = .init()) async -> Presentation.Outcome {
        await Presentation.run(card, request, framing: .probe, pause: noPause, watch: watch)
    }

    private func foreign(_ profile: TagProfile = .ntag215) -> SimulatedCard {
        let card = SimulatedCard(profile)
        card.area = [UInt8](repeating: 0x5A, count: profile.capacity)
        return card
    }

    func testPermissionIsForOneCardHoldingExactlyWhatWasSeen() async throws {
        for profile in TagProfile.all {
            let card = foreign(profile)
            let refused = await present(card, .init(destination: link))
            let permit = try XCTUnwrap(refused.offer)
            XCTAssertEqual(refused.content, .unfamiliar)

            let blank = SimulatedCard(profile)
            blank.memory[1] = 0x99
            blank.memory[3] = 0x88 ^ blank.memory[0] ^ blank.memory[1] ^ blank.memory[2]
            let other = await present(blank, .init(destination: link, purpose: .replace(permit)))
            XCTAssertEqual(other.verdict, .otherCard, "a blank card was not what the operator agreed to")
            XCTAssertEqual(blank.writeCommands, 0)

            card.memory[16 + profile.capacity - 1] ^= 1
            let changed = await present(card, .init(destination: link, purpose: .replace(permit)))
            XCTAssertEqual(changed.verdict, .unfamiliarContent)
            XCTAssertNotEqual(changed.offer, permit)
            XCTAssertEqual(card.writeCommands, 0)

            card.area = SimulatedCard(profile).area
            let emptied = await present(card, .init(destination: link, purpose: .replace(permit)))
            XCTAssertEqual(emptied.verdict, .otherCard)
            XCTAssertEqual(card.writeCommands, 0)

            let same = foreign(profile)
            let done = await present(same, .init(destination: link, purpose: .replace(permit)))
            XCTAssertEqual(done.verdict, .written)
        }
    }

    func testHiddenBytesAreOfferedNotOverwritten() async {
        let card = SimulatedCard()
        card.memory[16 + 9] = 0x41
        let refused = await present(card, .init(destination: link))
        XCTAssertEqual(refused.verdict, .occupiedWriteRegion)
        XCTAssertEqual(Scene(refused), .hiddenData)
        let done = await present(card, .init(destination: link, purpose: .replace(refused.offer!)))
        XCTAssertEqual(done.verdict, .written)
    }

    func testOnlyTheCardThatStartedAPresentationIsWritten() async {
        let card = SimulatedCard()
        let outcome = await present(card, .init(destination: link, uid: [4, 1, 2, 3, 4, 5, 6]))
        XCTAssertEqual(outcome.verdict, .cardMoved)
        XCTAssertNil(outcome.card)
        XCTAssertEqual(card.writeCommands, 0)
    }

    /// The reader keeps looking after an interrupted write. Whatever comes by
    /// next must not be written unless it is the card that was started.
    func testFinishingACardNeverWritesAnother() async {
        for stopAfter in 0...3 {
            for foreign in [false, true] {
                let card = foreign ? self.foreign() : SimulatedCard()
                var start = Presentation.Request(destination: link)
                if foreign { start = .init(destination: link, purpose: .replace(card.permit)) }
                card.leaveAfterWrites = stopAfter
                let torn = await present(card, start)
                let uid = Array(card.memory[0..<3] + card.memory[4..<8])
                card.dead = false
                card.leaveAfterWrites = nil

                let other = SimulatedCard()
                other.memory[1] = 0x99
                other.memory[3] = 0x88 ^ other.memory[0] ^ other.memory[1] ^ other.memory[2]
                let refused = await present(other, .init(destination: link, purpose: .finish(uid)))
                XCTAssertEqual(refused.verdict, .otherCard)
                XCTAssertEqual(other.writeCommands, 0)

                let done = await present(card, .init(destination: link, purpose: .finish(uid), recovery: torn.recovery))
                if foreign && card.writtenPages.isEmpty {
                    XCTAssertEqual(done.verdict, .unfamiliarContent, "nothing took, so the content still needs a yes")
                } else {
                    XCTAssertTrue(done.verdict.isVerifiedWrite, "\(stopAfter) \(foreign) \(done.verdict)")
                }
            }
        }
    }

    /// Two cards were left unfinished. One is being waited for; the other only
    /// passes by, and must not become the one that is written next.
    func testAPassingCardNeverTakesThePlaceOfTheOneAwaited() async throws {
        let a = SimulatedCard(), b = SimulatedCard()
        b.memory[1] = 0x99
        b.memory[3] = 0x88 ^ b.memory[0] ^ b.memory[1] ^ b.memory[2]
        var records: [[UInt8]: RecoveryRecord] = [:]
        for card in [a, b] {
            card.leaveAfterWrites = 2
            let torn = await present(card, .init(destination: link))
            let uid = try XCTUnwrap(torn.recovery?.uid)
            records[uid] = torn.recovery
            XCTAssertEqual(Presentation.Purpose.anyCard.after(torn, on: uid), .finish(uid))
        }
        let uidA = a.permit.uid, uidB = b.permit.uid, writes = b.writeCommands
        for purpose in [Presentation.Purpose.finish(uidA), .replace(a.permit)] {
            b.dead = true
            let passed = await present(b, .init(destination: link, uid: uidB, purpose: purpose, recovery: records[uidB]))
            XCTAssertEqual(Scene(passed), .stillPartial)
            XCTAssertEqual(purpose.after(passed, on: uidB), purpose)
            b.dead = false
            b.leaveAfterWrites = nil
            let back = await present(b, .init(destination: link, uid: uidB, purpose: purpose, recovery: records[uidB]))
            XCTAssertEqual(back.verdict, .otherCard)
            XCTAssertEqual(purpose.after(back, on: uidB), purpose)
            XCTAssertEqual(b.writeCommands, writes)
        }
        a.dead = false
        a.leaveAfterWrites = nil
        let done = await present(a, .init(destination: link, uid: uidA, purpose: .finish(uidA), recovery: records[uidA]))
        XCTAssertEqual(done.verdict, .finished)
        XCTAssertEqual(Presentation.Purpose.finish(uidA).after(done, on: uidA), .anyCard)
    }

    func testFinishingStopsWhenSomeoneElseWroteTheCard() async throws {
        let card = SimulatedCard()
        card.leaveAfterWrites = 2
        let torn = await present(card, .init(destination: link))
        card.dead = false
        card.leaveAfterWrites = nil
        let uid = try XCTUnwrap(torn.recovery?.uid)
        let theirs = try Ndef.encodeArea("https://example.org/theirs", profile: .ntag215)
        card.memory.replaceSubrange(16..<(16 + theirs.count), with: theirs)
        let writes = card.writeCommands
        let stopped = await present(card, .init(destination: link, purpose: .finish(uid), recovery: torn.recovery))
        XCTAssertEqual(stopped.verdict, .otherCard)
        XCTAssertEqual(card.writeCommands, writes)
    }

    /// A permission that ran out never turns into an ordinary write.
    func testAnExpiredPermissionIsAskedForAgain() async {
        let card = foreign()
        let late = await Presentation.run(card, .init(destination: link, purpose: .replace(card.permit)),
                                          pause: noPause, allowed: { false })
        XCTAssertEqual(late.verdict, .unfamiliarContent)
        XCTAssertEqual(late.offer, card.permit)
        let blank = SimulatedCard()
        let permit = Presentation.Permit(uid: Array(blank.memory[0..<3] + blank.memory[4..<8]), seen: card.area)
        let emptied = await Presentation.run(blank, .init(destination: link, purpose: .replace(permit)),
                                             pause: noPause, allowed: { false })
        XCTAssertEqual(emptied.verdict, .otherCard)
        XCTAssertEqual(card.writeCommands + blank.writeCommands, 0)
    }

    // MARK: Scenes

    func testProgressCountsEveryPageAndProofComesLast() async {
        var told: [String] = []
        let watch = Presentation.Watch(progress: { told.append("\($0)/\($1)") }, proving: { told.append("proof") })
        let outcome = await present(SimulatedCard(), .init(destination: link), watch: watch)
        XCTAssertEqual(outcome.verdict, .written)
        let pages = told.count - 2
        XCTAssertEqual(told, (0...pages).map { "\($0)/\(pages)" } + ["proof"])
    }

    /// The lantern lights for a proven card and for nothing else.
    func testLightMeansProof() async throws {
        XCTAssertEqual(Scene.allCases.filter(\.isLit), [.written, .finished, .already])
        XCTAssertEqual(Scene.allCases.filter { $0.ground == .leaf }, Scene.allCases.filter(\.isLit))

        let pages = try Ndef.writePlan(link, current: SimulatedCard().area, profile: .ntag215).count
        for exchange in 1...60 {
            let card = SimulatedCard()
            card.leaveAtExchange = exchange
            let outcome = await present(card, .init(destination: link))
            let scene = Scene(outcome)
            if outcome.stage == .untouched {
                XCTAssertEqual(card.writeCommands, 0)
                XCTAssertTrue([.moved, .unsupported].contains(scene), "\(exchange): \(scene)")
            } else if card.writtenPages.count < pages {
                XCTAssertEqual(scene, .partial, "\(exchange)")
            } else if outcome.verdict != .written {
                XCTAssertTrue([.unconfirmed, .partial].contains(scene), "\(exchange): \(scene)")
            }
            XCTAssertEqual(scene.isLit, outcome.verdict.isVerifiedWrite)
        }
    }

    func testACardLeftUnfinishedIsNeverCalledUnchanged() async {
        let card = SimulatedCard()
        card.leaveAfterWrites = 2
        let torn = await present(card, .init(destination: link))
        XCTAssertEqual(Scene(torn), .partial)
        let again = await present(card, .init(destination: link, recovery: torn.recovery))
        XCTAssertTrue(again.recovery == torn.recovery)
        XCTAssertNotEqual(Scene(again), .moved)
        card.dead = false
        card.leaveAfterWrites = nil
        let done = await present(card, .init(destination: link, recovery: torn.recovery))
        XCTAssertEqual(Scene(done), .finished)
        XCTAssertEqual(done.content, .ourInterruptedWrite)
    }

    func testReadingShowsWhatIsThere() async {
        let card = SimulatedCard()
        func read() async -> Presentation.Outcome { await present(card, .init(destination: "", inspectOnly: true)) }
        var outcome = await read()
        XCTAssertEqual(Scene(outcome), .readBlank)
        card.area = foreign().area
        outcome = await read()
        XCTAssertEqual(Scene(outcome), .readUnknown)
        let written = SimulatedCard()
        _ = await present(written, .init(destination: link))
        outcome = await present(written, .init(destination: "", inspectOnly: true))
        XCTAssertEqual(Scene(outcome), .readLink)
        XCTAssertEqual(outcome.content, .link(link))
        XCTAssertEqual(written.writeCommands, written.writtenPages.count)
    }
}
