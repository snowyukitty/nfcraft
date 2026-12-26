import XCTest

/// Whole visits, tapped through the real screens in a Simulator with a pretend
/// reader. They prove the screens and the words, never NFC.
///
/// The language and text size come from the environment of the test run
/// (NFCRAFT_LANGUAGE, NFCRAFT_TEXT), so one set of visits covers them all.
final class FlowTests: XCTestCase {
    private let link = "https://example.com/portfolio"
    private let app = XCUIApplication()
    private var shots = 0
    private var language: String { ProcessInfo.processInfo.environment["NFCRAFT_LANGUAGE"] ?? "en" }

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ environment: [String: String]) {
        let place = ["ja": "ja_JP", "zh-Hant": "zh_TW"][language] ?? "en_US"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", place]
        if let text = ProcessInfo.processInfo.environment["NFCRAFT_TEXT"] {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", text]
        }
        app.launchEnvironment = environment
        app.launch()
    }

    private func shoot(_ name: String) {
        shots += 1
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = String(format: "%02d-%@", shots, name)
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The status by its words in the running language.
    private func expect(_ key: String, _ seconds: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line) {
        let words = word(key), status = app.descendants(matching: .any)["status"]
        let end = Date().addingTimeInterval(seconds)
        var seen = ""
        while true {
            if status.exists { seen = status.label }
            if seen.contains(words) { return }
            if Date() > end { break }
            usleep(500_000)
        }
        XCTFail("expected \(words), saw \(seen)", file: file, line: line)
    }

    /// Scrolls until the element is clear of the buttons at the bottom.
    private func reach(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<4 where element.frame.maxY > dock { app.swipeUp(velocity: .slow) }
    }

    private var dock: CGFloat { primary.exists ? primary.frame.minY - 14 : app.frame.maxY }

    /// Read from the app's own strings, so the tests hold no copy of the copy.
    private func word(_ key: String) -> String {
        let folder = ProcessInfo.processInfo.environment["NFCRAFT_WORDS"] ?? ""
        let table = NSDictionary(contentsOfFile: "\(folder)/\(language).lproj/Localizable.strings") as? [String: String]
        XCTAssertNotNil(table?[key], "\(key) in \(folder)")
        return table?[key] ?? key
    }

    private var primary: XCUIElement { app.buttons["primary"] }

    /// The sheet has closed and the next card may start.
    private func waitUntilReady() {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"),
                                              object: primary)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 60), .completed)
    }

    private func audit() throws {
        guard #available(iOS 17.0, *) else { return }
        let kinds: XCUIAccessibilityAuditType = [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription,
                                                  .trait, .textClipped]
        // A busy hosted Mac sometimes runs out of time; that is not a finding.
        do { try audit(kinds) } catch let late as NSError where late.code == -56 { try audit(kinds) }
    }

    @available(iOS 17.0, *)
    private func audit(_ kinds: XCUIAccessibilityAuditType) throws {
        try app.performAccessibilityAudit(for: kinds) { issue in
            let label = issue.element?.label ?? ""
            print("AUDIT", issue.compactDescription, "|", label, "|", issue.element?.identifier ?? "")
            // The system draws its own paste button, and an address is what it is.
            let address = issue.auditType == .sufficientElementDescription && label.contains("example.")
            // What is sliding under the bottom buttons fades on its way.
            let fading = issue.auditType == .contrast && (issue.element?.frame.maxY ?? 0) > self.dock
            return fading || issue.element?.identifier == "system-paste" || address
        }
    }

    func testFirstVisitTypesALinkAndWritesACard() throws {
        UIPasteboard.general.items = []
        launch(["NFCRAFT_PACE": "3"])
        expect("no_link_title")
        shoot("first")
        // Nothing to paste, so typing is the one filled button.
        primary.tap()
        let field = app.descendants(matching: .any)["url"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText("example.com/portfolio")
        XCTAssertTrue(app.staticTexts["verdict"].waitForExistence(timeout: 20))
        shoot("editor")
        app.buttons["save"].tap()
        expect("ready_write_title")
        sleep(1)
        shoot("ready")
        try audit()
        primary.tap()
        expect("seek_write_title")
        shoot("seeking")
        expect("written_title")
        waitUntilReady()
        sleep(2)
        shoot("written")
        try audit()
    }

    func testPastingALinkIsOnePress() {
        UIPasteboard.general.string = "example.com/portfolio"
        launch([:])
        expect("no_link_title")
        shoot("something-to-paste")
        app.descendants(matching: .any)["system-paste"].firstMatch.tap()
        expect("ready_write_title")
        shoot("pasted")
    }

    func testATornCardIsFinishedWithoutAnotherTap() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "torn:7 blank:7"])
        primary.tap()
        expect("finished_title")
        waitUntilReady()
        let details = app.buttons[word("details")]
        reach(details)
        details.tap()
        sleep(1)
        shoot("finished-details")
    }

    func testAnUnfinishedCardIsNotForgotten() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "torn:7 never"])
        primary.tap()
        expect("partial_title")
        shoot("partial-reader-on")
        app.buttons["Cancel"].tap()
        waitUntilReady()
        shoot("partial")
        primary.tap()
        expect("wait_same_title")
        shoot("waiting-for-it")
        app.buttons["Cancel"].tap()
        expect("still_partial_title")
    }

    /// The sheet stays on after an interrupted write. A blank card that comes
    /// by then is not the one that was started.
    func testAnInterruptedWriteWaitsForItsOwnCard() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "torn:7 blank:8 blank:7", "NFCRAFT_PACE": "2"])
        primary.tap()
        expect("other_card_title")
        waitUntilReady()
        shoot("other-while-unfinished")
        primary.tap()
        expect("finished_title")
    }

    func testAFullPhoneNeverPretendsToForget() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_STORE": "stuck"])
        let recent = app.buttons[word("recent_button")]
        reach(recent)
        recent.tap()
        app.buttons[word("clear_history")].tap()
        app.alerts.buttons[word("clear_history")].tap()
        XCTAssertTrue(app.staticTexts[word("save_failed")].waitForExistence(timeout: 10))
        shoot("not-saved")
        XCTAssertTrue(recent.exists)
    }

    func testUnfamiliarContentIsReplacedOnlyAfterAsking() throws {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "foreign:9"])
        primary.tap()
        expect("unfamiliar_title")
        waitUntilReady()
        shoot("unfamiliar")
        try audit()
        primary.tap()
        let yes = app.alerts.buttons[word("replace_confirm")]
        XCTAssertTrue(yes.waitForExistence(timeout: 30))
        shoot("replace")
        yes.tap()
        expect("written_title")
    }

    func testAPermissionEndsWithItsSheet() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "foreign:9 slips:9 never foreign:9"])
        primary.tap()
        expect("unfamiliar_title")
        waitUntilReady()
        primary.tap()
        let yes = app.alerts.buttons[word("replace_confirm")]
        XCTAssertTrue(yes.waitForExistence(timeout: 30))
        yes.tap()
        expect("moved_title")
        app.buttons["Cancel"].tap()
        waitUntilReady()
        primary.tap()
        expect("unfamiliar_title")
    }

    func testAnotherCardIsNotWhatWasAgreedTo() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "foreign:9 blank:10"])
        primary.tap()
        expect("unfamiliar_title")
        waitUntilReady()
        primary.tap()
        let yes = app.alerts.buttons[word("replace_confirm")]
        XCTAssertTrue(yes.waitForExistence(timeout: 30))
        yes.tap()
        expect("other_card_title")
    }

    func testReadingACardAndUsingItsLink() throws {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "linked", "NFCRAFT_READ": "1"])
        expect("ready_read_title")
        shoot("ready-read")
        try audit()
        primary.tap()
        expect("read_link_title")
        waitUntilReady()
        shoot("read")
        try audit()
        primary.tap()
        expect("ready_read_title")
        XCTAssertTrue(app.descendants(matching: .any)["link"].firstMatch.label.contains("https://example.org/hello"))
        shoot("used")
    }

    func testCardsThatMustNotBeWritten() {
        for (card, title) in [("locked", "protected_title"), ("faulty", "aside_title"), ("payment", "unsupported_title")] {
            launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": card])
            primary.tap()
            expect(title)
            waitUntilReady()
            shoot(card)
        }
        let long = "https://example.com/" + String(repeating: "a", count: 150)
        launch(["NFCRAFT_LINKS": long, "NFCRAFT_CARD": "blank:3:213"])
        primary.tap()
        expect("too_long_title")
        waitUntilReady()
        shoot("too-long")
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "none"])
        expect("no_nfc_title")
        shoot("no-nfc")
    }

    func testABatchHangsItsLanterns() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "blank:21 blank:22:213 blank:23:216 blank:24", "NFCRAFT_PACE": "0.4"])
        for _ in 0..<4 {
            waitUntilReady()
            primary.tap()
            sleep(1)
        }
        waitUntilReady()
        let four = String(format: word("cards_done_other"), 4)
        let tally = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", four)).firstMatch
        XCTAssertTrue(tally.waitForExistence(timeout: 15))
        shoot("batch")
    }

    func testCancellingLeavesEverythingAsItWas() {
        launch(["NFCRAFT_LINKS": link, "NFCRAFT_CARD": "never"])
        primary.tap()
        expect("seek_write_title")
        app.buttons["Cancel"].tap()
        expect("ready_write_title")
    }

    func testThePages() throws {
        let links = [link, "https://example.org", "https://garden.example.net/plants/tomato-seedlings/watering-guide?from=card"]
        launch(["NFCRAFT_LINKS": links.joined(separator: " ")])
        let recent = app.buttons[word("recent_button")]
        reach(recent)
        recent.tap()
        sleep(1)
        shoot("recent")
        try audit()
        app.buttons["close"].tap()
        app.buttons[word("help_title")].tap()
        sleep(1)
        shoot("guide")
        try audit()
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        shoot("guide-end")
        app.buttons["close"].tap()
        for (entry, name) in [("labels_title", "labels"), ("transfer_links", "transfer"), ("privacy_title", "privacy")] {
            app.buttons[word("more_title")].tap()
            sleep(1)
            if name == "labels" { shoot("menu") }
            app.buttons[word(entry)].tap()
            sleep(1)
            shoot(name)
            try audit()
            app.buttons["close"].tap()
            sleep(1)
        }
    }

    func testGallery() {
        launch(["NFCRAFT_GALLERY": "1"])
        sleep(2)
        shoot("gallery")
        for i in 1...3 {
            app.swipeUp()
            sleep(1)
            shoot("gallery-\(i)")
        }
    }
}
