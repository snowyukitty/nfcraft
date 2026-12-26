import SwiftUI
import UIKit
import NfcraftKit

/// The state behind the one screen.
///
/// It shows an `Outcome`; it never decides whether a card was written. While
/// the reader is on nothing here may change what a card gets, so a card always
/// finishes the job it started with.
@MainActor
final class Workbench: ObservableObject {
    typealias Scene = NfcraftKit.Scene

    /// The questions that need an answer before anything else happens.
    enum Ask: Equatable {
        case replace(Presentation.Permit)
        case leaveUnfinished(String, toRead: Bool)
    }

    private static let permitSeconds: TimeInterval = 60
    /// A card that keeps failing is not tried for a whole minute.
    private static let triesPerReading = 6

    @Published private(set) var scene = Scene.noLink
    @Published private(set) var outcome: Presentation.Outcome?
    @Published private(set) var link: String
    @Published private(set) var readOnly: Bool
    @Published private(set) var recent: RecentURLs
    /// Card ID to the link it was proven to hold, in the order the cards were finished.
    @Published private(set) var proven: [(uid: [UInt8], link: String)] = []
    @Published private(set) var progress = (done: 0, total: 0)
    /// The system sheet is open, or still closing.
    @Published private(set) var reading = false
    /// Nothing that decides what a card gets may change now.
    var busy: Bool { reading || running }
    @Published private(set) var newLink = false
    @Published var ask: Ask?
    @Published var toast: String?

    private let reader: CardReader
    private let store: Store
    /// What this run knows about each card it left incomplete or that failed
    /// its proof. A card's identity and contents stay in memory only.
    private var records: [[UInt8]: RecoveryRecord] = [:]
    private var permit: (grant: Presentation.Permit, until: Date)?
    private var framing: Presentation.FramingChoice = .probe
    @Published private var running = false
    private var tries = 0

    init(reader: CardReader, store: Store = Store()) {
        self.reader = reader
        self.store = store
        let saved = store.load()
        link = Ndef.problem(saved.link) == nil ? saved.link : ""
        readOnly = saved.readOnly
        recent = RecentURLs(saved: saved.recent)
        reader.delegate = self
        scene = idle()
    }

    // MARK: What is on screen

    var hasLink: Bool { !link.isEmpty }

    /// The link read from a card, only when it is one this app can use again.
    var heldLink: String? {
        guard scene == .readLink, case .link(let held)? = outcome?.content else { return nil }
        return held
    }

    var title: String { words(key(scene) + "_title") }

    var message: String {
        switch scene {
        case .writing where progress.total > 0:
            return words("writing_count", min(progress.done + 1, progress.total), progress.total)
        case .readLink:
            return LinkInput.host(heldLink)
        case .written:
            if case .link(let before)? = outcome?.content {
                return words("written_over_detail", LinkInput.host(before))
            }
        case .tooLong:
            if let outcome, let card = outcome.card, outcome.needed > 0 {
                return words("too_long_sizes", outcome.needed, card.profile.name, card.profile.capacity)
            }
        case .readyRead where newLink:
            return words("new_link_detail")
        default: break
        }
        return words(key(scene) + "_detail")
    }

    private func key(_ scene: Scene) -> String {
        switch scene {
        case .noLink: return "no_link"
        case .readyWrite: return "ready_write"
        case .readyRead: return "ready_read"
        case .noNFC: return "no_nfc"
        case .seekWrite: return "seek_write"
        case .seekRead: return "seek_read"
        case .waitSame: return "wait_same"
        case .checking, .writing, .proving, .weak, .written, .finished, .already, .moved, .unfamiliar,
             .protected, .unsupported, .problem, .partial, .unconfirmed: return scene.rawValue
        case .readLink: return "read_link"
        case .readBlank: return "read_blank"
        case .readUnknown: return "read_unknown"
        case .movedReading: return "moved_reading"
        case .hiddenData: return "hidden"
        case .otherCard: return "other_card"
        case .tooLong: return "too_long"
        case .stillPartial: return "still_partial"
        case .setAside: return "aside"
        case .asideChanged: return "aside_changed"
        }
    }

    /// The card's own face once its link is known, or the face it is about to
    /// get. A card that was refused or set aside keeps the plain one.
    var faceOnStage: LinkFace {
        if scene == .readLink { return LinkFace(link: heldLink) }
        if scene.ground == .orange || scene.ground == .coral || readOnly && !scene.isLit { return .brand }
        return LinkFace(link: outcome?.request.destination ?? link)
    }

    var slip: String {
        if scene == .readLink { return LinkInput.host(heldLink) }
        return scene.isLit || scene == .tooLong ? LinkInput.host(outcome?.request.destination) : ""
    }

    private func idle() -> Scene {
        if !reader.isAvailable { return .noNFC }
        if readOnly { return .readyRead }
        return hasLink ? .readyWrite : .noLink
    }

    /// Leaves any result behind and returns to waiting.
    func rest() {
        guard !busy else { return }
        outcome = nil
        permit = nil
        scene = idle()
    }

    private func show(_ next: Scene) {
        let changed = next != scene
        scene = next
        // Page counts are for the eye. Speaking each one would bury the result.
        if changed && UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: title + ". " + message)
        }
    }

    // MARK: Changing what the next card gets

    private func save() {
        store.save(Saved(link: link, readOnly: readOnly, recent: recent.entries))
    }

    func choose(readOnly read: Bool) {
        guard !busy, read != readOnly else { return }
        readOnly = read
        newLink = false
        save()
        rest()
    }

    /// The only way a link becomes the target. A link that came off a card also
    /// moves the app to Read, so nothing is written by surprise.
    func set(link value: String, toRead: Bool = false) {
        guard !busy, Ndef.problem(value) == nil else { return }
        if records.values.contains(where: { !$0.distrusted && $0.target != value }) {
            ask = .leaveUnfinished(value, toRead: toRead)
        } else {
            commit(value, toRead)
        }
    }

    func leaveUnfinished(_ value: String, toRead: Bool) {
        guard !busy else { return }
        // A card that failed its proof is remembered whatever the link is.
        records = records.filter { $0.value.distrusted || $0.value.target == value }
        commit(value, toRead)
    }

    private func commit(_ value: String, _ toRead: Bool) {
        link = value
        recent.remember(value)
        if toRead {
            readOnly = true
            newLink = true
        }
        save()
        rest()
    }

    func clearRecent() {
        recent.clear()
        save()
    }

    func importLinks(_ merged: [String]) {
        guard !busy else { return }
        recent = RecentURLs(saved: merged)
        readOnly = true
        newLink = false
        save()
        rest()
        toast = words("import_complete")
    }

    // MARK: Cards

    /// The person asked for a card. Until the sheet has closed again, nothing
    /// above can change what that card gets.
    func begin() {
        guard !busy, reader.isAvailable, readOnly || hasLink else { return }
        reading = true
        tries = 0
        toast = nil
        progress = (0, 0)
        outcome = nil
        show(permit != nil ? .waitSame : readOnly ? .seekRead : .seekWrite)
        reader.start(title + "\n" + message)
    }

    func askToReplace() {
        guard !busy, let offer = outcome?.offer else { return }
        ask = .replace(offer)
    }

    /// Allows one write, to this card, holding exactly what was seen.
    func replace(_ offer: Presentation.Permit) {
        guard !busy else { return }
        permit = (offer, Date().addingTimeInterval(Workbench.permitSeconds))
        begin()
    }

    /// Leaving the app ends any permission to replace unfamiliar content.
    func left() {
        guard !running else { return }
        permit = nil
    }

    private func present(_ uid: [UInt8], _ link: Type2Link) {
        running = true
        tries += 1
        progress = (0, 0)
        show(.checking)
        reader.say(title + "\n" + message)
        let request = Presentation.Request(
            destination: self.link, inspectOnly: readOnly, uid: uid,
            permit: permit.flatMap { $0.until > Date() ? $0.grant : nil }, recovery: records[uid])
        let station = Station(link, framing: framing)
        Task {
            let outcome = await station.present(request, watch: watch())
            finish(uid, outcome)
        }
    }

    private func watch() -> Presentation.Watch {
        // The presentation runs off the main actor; its news arrives in order.
        func tell(_ work: @escaping @MainActor (Workbench) -> Void) {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.running else { return }
                    work(self)
                    self.reader.say(self.title + "\n" + self.message)
                }
            }
        }
        return Presentation.Watch(
            struggling: { tell { $0.show(.weak) } },
            progress: { done, total in
                tell {
                    $0.progress = (done, total)
                    $0.show(.writing)
                }
            },
            proving: { tell { $0.show(.proving) } })
    }

    private func finish(_ uid: [UInt8], _ result: Presentation.Outcome) {
        running = false
        records[uid] = result.recovery
        if let known = result.framing, !known.appendsCRC { framing = .fixed(known) }
        // Permission is for one attempt, unless the card left before it was used.
        if result.verdict != .cardMoved { permit = nil }
        let good = result.verdict.isVerifiedWrite || result.verdict == .alreadyDone
        let confirmed = result.verdict == .alreadyDone && result.request.recovery != nil && result.recovery == nil
        // Pages were sent and not proven, so the earlier proof no longer describes this card.
        if result.stage != .untouched && !good || result.verdict.isVerifiedWrite || confirmed {
            proven.removeAll { $0.uid == uid }
        }
        if result.verdict.isVerifiedWrite || confirmed { proven.append((uid, result.request.destination)) }
        if result.stage != .untouched, recent.remember(result.request.destination) { save() }
        newLink = false
        outcome = result
        let next = Scene(result)
        show(next)
        signal(next)
        let words = title + "\n" + message
        if reading && next.wantsCardAgain && tries < Workbench.triesPerReading {
            // The sheet stays open: holding the card again is all it takes.
            reader.lookAgain(words)
        } else {
            reader.close(words, good: Workbench.wentWell(next))
        }
    }

    /// The hand is around the phone, so each kind of ending feels different.
    private func signal(_ scene: Scene) {
        let feeling: UINotificationFeedbackGenerator.FeedbackType
        if Workbench.wentWell(scene) {
            feeling = .success
        } else {
            feeling = scene.ground == .coral || scene.ground == .pink ? .error : .warning
        }
        UINotificationFeedbackGenerator().notificationOccurred(feeling)
    }

    /// The system's check mark means "done", which a finished reading is too.
    /// For a write it appears only when the lantern is lit.
    private static func wentWell(_ scene: Scene) -> Bool {
        scene.isLit || scene.ground == .lilac && scene != .movedReading
    }
}

extension Workbench: CardReaderDelegate {
    func readerFound(uid: [UInt8], link: Type2Link) {
        guard reading, !running else { return }
        present(uid, link)
    }

    func readerFoundForeignCard() {
        guard reading, !running else { return }
        permit = nil
        outcome = nil
        show(.unsupported)
        signal(.unsupported)
        reader.close(title + "\n" + message, good: false)
    }

    func readerEnded(_ reason: CardReaderEnd) {
        reading = false
        // A card still being closed reports its own ending, from what was sent to it.
        guard !running else { return }
        if scene.isSeeking { rest() }
        switch reason {
        case .closed: break
        case .busy: toast = words("nfc_busy")
        case .failed: toast = words("nfc_failed")
        }
    }
}
