import CoreNFC
import NfcraftKit

/// What the reader tells the screen. Always called on the main actor.
@MainActor
protocol CardReaderDelegate: AnyObject {
    /// One card answered. The reader waits until it is told what comes next.
    func readerFound(uid: [UInt8], link: Type2Link)
    /// Something answered that cannot be one of the supported cards.
    func readerFoundForeignCard()
    /// The system sheet is gone and a new reading may start.
    func readerEnded(_ reason: CardReaderEnd)
}

enum CardReaderEnd {
    /// Closed by the app, by the person, or by the time limit.
    case closed
    /// Another app, or the system, is using NFC.
    case busy
    case failed
}

/// The reader behind the system's scanning sheet.
@MainActor
protocol CardReader: AnyObject {
    var delegate: CardReaderDelegate? { get set }
    var isAvailable: Bool { get }
    func start(_ message: String)
    func say(_ message: String)
    /// Keep the same sheet open and look for a card again.
    func lookAgain(_ message: String)
    /// Close the sheet: with the system's check mark, or with its warning.
    func close(_ message: String, good: Bool)
}

/// Core NFC. It carries bytes and nothing else: which card this is, whether it
/// may be written and whether it was written are all NfcraftKit's to decide.
@MainActor
final class CoreNFCReader: NSObject, CardReader {
    weak var delegate: CardReaderDelegate?
    private var session: NFCTagReaderSession?
    private var link: CoreNFCLink?

    var isAvailable: Bool { NFCTagReaderSession.readingAvailable }

    func start(_ message: String) {
        // On the main queue, so the session and the screen never race.
        guard session == nil,
              let next = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: .main) else {
            if session == nil { delegate?.readerEnded(.failed) }
            return
        }
        session = next
        next.alertMessage = message
        next.begin()
    }

    func say(_ message: String) {
        session?.alertMessage = message
    }

    func lookAgain(_ message: String) {
        session?.alertMessage = message
        link?.close()
        link = nil
        session?.restartPolling()
    }

    func close(_ message: String, good: Bool) {
        link?.close()
        link = nil
        if good {
            session?.alertMessage = message
            session?.invalidate()
        } else {
            session?.invalidate(errorMessage: message)
        }
    }

    private func found(_ tags: [NFCTag], in from: NFCTagReaderSession) {
        guard from === session else { return }
        guard tags.count == 1, let first = tags.first else {
            // Never pick one. Give the person a moment to take the others away.
            from.alertMessage = words("several_cards")
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 700_000_000)
                if self?.session === from { from.restartPolling() }
            }
            return
        }
        // An NTAG21x reports as MIFARE Ultralight. The family is only a hint:
        // GET_VERSION decides, and nothing is written before it has.
        guard case .miFare(let card) = first, card.mifareFamily == .ultralight || card.mifareFamily == .unknown else {
            delegate?.readerFoundForeignCard()
            return
        }
        let next = CoreNFCLink(from, first, card)
        link = next
        delegate?.readerFound(uid: [UInt8](card.identifier), link: next)
    }

    private func ended(_ error: Error, _ from: NFCTagReaderSession) {
        guard from === session else { return }
        link?.close()
        link = nil
        session = nil
        switch (error as? NFCReaderError)?.code {
        case .readerSessionInvalidationErrorSystemIsBusy: delegate?.readerEnded(.busy)
        case .readerErrorUnsupportedFeature, .readerErrorSecurityViolation, .readerErrorRadioDisabled:
            delegate?.readerEnded(.failed)
        default: delegate?.readerEnded(.closed)
        }
    }
}

extension CoreNFCReader: NFCTagReaderSessionDelegate {
    // The session was given the main queue, so these are already on it.
    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        MainActor.assumeIsolated { found(tags, in: session) }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        MainActor.assumeIsolated { ended(error, session) }
    }
}

/// One card in the field. Every exchange ends: with an answer, with Core NFC's
/// error, or after `patience`, because an exchange that never came back would
/// leave a card half-written with nobody saying so.
final class CoreNFCLink: Type2Link {
    private static let patience: DispatchTimeInterval = .seconds(2)

    private let session: NFCTagReaderSession
    private let tag: NFCTag
    private let card: NFCMiFareTag
    private let state = NSLock()
    private var connected = false
    private var closed = false

    /// Core NFC does not say.
    let maxResponseBytes: Int? = nil

    init(_ session: NFCTagReaderSession, _ tag: NFCTag, _ card: NFCMiFareTag) {
        self.session = session
        self.tag = tag
        self.card = card
    }

    /// The reader has moved on. Nothing more is sent to this card.
    func close() {
        state.withLock { closed = true }
    }

    func connect() async throws {
        let ready = try state.withLock { () throws -> Bool in
            if closed { throw LinkError("The reader has closed.") }
            return connected
        }
        if ready { return }
        try await once { done in
            self.session.connect(to: self.tag) { error in
                done(error.map { .failure(CoreNFCLink.plain($0)) } ?? .success(()))
            }
        }
        state.withLock { connected = true }
    }

    /// The session owns the link; this only makes the next `connect` a real one.
    func disconnect() async {
        state.withLock { connected = false }
    }

    func transceive(_ command: [UInt8]) async throws -> [UInt8] {
        if state.withLock({ closed }) { throw LinkError("The reader has closed.") }
        return try await once { done in
            self.card.sendMiFareCommand(commandPacket: Data(command)) { (answer: Data, error: Error?) in
                done(error.map { .failure(CoreNFCLink.plain($0)) } ?? .success([UInt8](answer)))
            }
        }
    }

    /// Codes only: a system description could carry something about the card.
    private static func plain(_ error: Error) -> LinkError {
        LinkError("Core NFC error \((error as NSError).code)")
    }

    /// Resumes exactly once, whoever answers first.
    private func once<T>(_ work: @escaping (@escaping (Result<T, LinkError>) -> Void) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let lock = NSLock()
            var waiting: CheckedContinuation<T, Error>? = continuation
            func finish(_ result: Result<T, LinkError>) {
                let first = lock.withLock { () -> CheckedContinuation<T, Error>? in
                    defer { waiting = nil }
                    return waiting
                }
                first?.resume(with: result.mapError { $0 as Error })
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + CoreNFCLink.patience) {
                finish(.failure(LinkError("No answer in time.")))
            }
            work(finish)
        }
    }
}
