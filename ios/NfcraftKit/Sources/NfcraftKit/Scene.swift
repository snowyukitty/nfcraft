/// Everything the screen can be saying. One value drives the colour, the
/// drawing, the words and the touch, so they cannot disagree.
///
/// The ground is a grammar, the same as on Android: sky, nothing has changed;
/// lilac, only reading; sun, keep holding; leaf, proven; orange, stopped with
/// the card untouched; pink, the card may have changed; coral, do not use this
/// card.
public enum Scene: String, CaseIterable {
    case noLink, readyWrite, readyRead, noNFC
    /// The reader is on and waiting. An iPhone reads only when asked, so
    /// being ready and actually looking are two different things.
    case seekWrite, seekRead, waitSame
    case checking, writing, proving, weak
    case written, finished, already
    case readLink, readBlank, readUnknown
    case moved, movedReading, unfamiliar, hiddenData, otherCard, tooLong
    case protected, unsupported, problem
    case partial, stillPartial, unconfirmed, setAside, asideChanged

    public enum Ground: String { case butter, sky, lilac, sun, leaf, orange, pink, coral }
    public enum Face { case asleep, awake, lit, puzzled, half }

    public var ground: Ground {
        switch self {
        case .noNFC: return .butter
        case .noLink, .readyWrite, .seekWrite, .moved: return .sky
        case .readyRead, .seekRead, .readLink, .readBlank, .readUnknown, .movedReading: return .lilac
        case .checking, .writing, .proving, .weak: return .sun
        case .written, .finished, .already: return .leaf
        case .waitSame, .unfamiliar, .hiddenData, .otherCard, .tooLong, .protected, .unsupported, .problem:
            return .orange
        case .partial, .stillPartial, .unconfirmed: return .pink
        case .setAside, .asideChanged: return .coral
        }
    }

    public var face: Face {
        switch self {
        case .written, .finished, .already: return .lit
        case .checking, .writing, .proving, .weak, .readLink, .unconfirmed: return .awake
        case .readUnknown, .waitSame, .unfamiliar, .hiddenData, .otherCard, .unsupported: return .puzzled
        case .partial, .stillPartial: return .half
        default: return .asleep
        }
    }

    /// Light means proof: the one place that decides it.
    public var isLit: Bool { face == .lit }

    /// A card is on the phone and must stay there.
    public var isHolding: Bool { ground == .sun }

    /// The reader is on, and no card has answered yet.
    public var isSeeking: Bool { self == .seekWrite || self == .seekRead || self == .waitSame }

    /// Holding a card again is the next step, so the reader can simply stay on.
    public var wantsCardAgain: Bool {
        switch self {
        case .moved, .movedReading, .partial, .stillPartial, .unconfirmed: return true
        default: return false
        }
    }

    /// The scene a finished presentation must be shown as.
    public init(_ outcome: Presentation.Outcome) {
        switch outcome.verdict {
        case .written: self = .written
        case .finished: self = .finished
        case .alreadyDone: self = .already
        case .inspected:
            switch outcome.content {
            case .link: self = .readLink
            case .blank: self = .readBlank
            default: self = .readUnknown
            }
        case .noDestination: self = .noLink
        case .tooLong: self = .tooLong
        case .unfamiliarContent: self = .unfamiliar
        case .occupiedWriteRegion: self = .hiddenData
        case .otherCard: self = .otherCard
        case .refused: self = .protected
        case .unsupportedCard: self = .unsupported
        case .cardMoved:
            self = outcome.stillUnfinished ? .stillPartial : outcome.request.inspectOnly ? .movedReading : .moved
        case .writeInterrupted: self = .partial
        case .notConfirmed: self = .unconfirmed
        case .readbackDiffers: self = .setAside
        case .identityChanged: self = .asideChanged
        case .unexpectedGeometry, .framingUnconfirmed, .busy, .failed:
            // What was sent decides the story, not which failure ended it.
            switch outcome.stage {
            case .untouched: self = outcome.stillUnfinished ? .stillPartial : .problem
            case .writing: self = .partial
            case .committed: self = .unconfirmed
            }
        }
    }
}
