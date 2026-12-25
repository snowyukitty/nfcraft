package best.tgs.cardwriter;

/**
 * Everything the screen can be saying. One value drives the colour, the
 * drawing, the words and the vibration, so they cannot disagree.
 *
 * The ground is a grammar: blue, nothing has changed; lilac, only reading;
 * yellow, keep holding; green, proven; orange, stopped with the card
 * untouched; pink, the card may have changed; coral, do not use this card.
 */
enum Scene {
    NO_LINK(Look.SKY, Face.ASLEEP, R.string.no_link_title, R.string.no_link_detail),
    READY_WRITE(Look.SKY, Face.ASLEEP, R.string.ready_write_title, R.string.ready_write_detail),
    READY_READ(Look.LILAC, Face.ASLEEP, R.string.ready_read_title, R.string.ready_read_detail),
    EDITING(Look.BUTTER, Face.ASLEEP, R.string.editing_title, R.string.editing_detail),
    NFC_OFF(Look.BUTTER, Face.ASLEEP, R.string.nfc_off_title, R.string.nfc_off_detail),
    NO_NFC(Look.BUTTER, Face.ASLEEP, R.string.no_nfc_title, R.string.no_nfc_detail),

    CHECKING(Look.SUN, Face.AWAKE, R.string.hold_title, R.string.checking_detail),
    WRITING(Look.SUN, Face.AWAKE, R.string.hold_title, R.string.writing_detail),
    PROVING(Look.SUN, Face.AWAKE, R.string.hold_title, R.string.proving_detail),
    WEAK(Look.SUN, Face.AWAKE, R.string.weak_title, R.string.weak_detail),

    WRITTEN(Look.LEAF, Face.LIT, R.string.written_title, R.string.written_detail),
    FINISHED(Look.LEAF, Face.LIT, R.string.finished_title, R.string.finished_detail),
    ALREADY(Look.LEAF, Face.LIT, R.string.already_title, R.string.already_detail),

    READ_LINK(Look.LILAC, Face.AWAKE, R.string.read_link_title, 0),
    READ_BLANK(Look.LILAC, Face.ASLEEP, R.string.read_blank_title, R.string.read_blank_detail),
    READ_UNKNOWN(Look.LILAC, Face.PUZZLED, R.string.read_unknown_title, R.string.read_unknown_detail),

    MOVED(Look.SKY, Face.ASLEEP, R.string.moved_title, R.string.moved_detail),
    MOVED_READING(Look.LILAC, Face.ASLEEP, R.string.moved_title, R.string.moved_reading_detail),
    UNFAMILIAR(Look.ORANGE, Face.PUZZLED, R.string.unfamiliar_title, R.string.unfamiliar_detail),
    HIDDEN_DATA(Look.ORANGE, Face.PUZZLED, R.string.hidden_title, R.string.hidden_detail),
    WAIT_SAME(Look.ORANGE, Face.PUZZLED, R.string.wait_same_title, R.string.wait_same_detail),
    OTHER_CARD(Look.ORANGE, Face.PUZZLED, R.string.other_card_title, R.string.other_card_detail),
    TOO_LONG(Look.ORANGE, Face.ASLEEP, R.string.too_long_title, R.string.too_long_detail),
    PROTECTED(Look.ORANGE, Face.ASLEEP, R.string.protected_title, R.string.protected_detail),
    UNSUPPORTED(Look.ORANGE, Face.PUZZLED, R.string.unsupported_title, R.string.unsupported_detail),
    PROBLEM(Look.ORANGE, Face.ASLEEP, R.string.problem_title, R.string.problem_detail),

    PARTIAL(Look.PINK, Face.HALF, R.string.partial_title, R.string.partial_detail),
    STILL_PARTIAL(Look.PINK, Face.HALF, R.string.still_partial_title, R.string.still_partial_detail),
    UNCONFIRMED(Look.PINK, Face.AWAKE, R.string.unconfirmed_title, R.string.unconfirmed_detail),
    SET_ASIDE(Look.CORAL, Face.ASLEEP, R.string.aside_title, R.string.aside_detail),
    ASIDE_CHANGED(Look.CORAL, Face.ASLEEP, R.string.aside_title, R.string.aside_changed_detail);

    enum Face { ASLEEP, AWAKE, LIT, PUZZLED, HALF }

    final int ground;
    final Face face;
    final int title;
    final int detail;

    Scene(int ground, Face face, int title, int detail) {
        this.ground = ground;
        this.face = face;
        this.title = title;
        this.detail = detail;
    }

    /** Light means proof: the one place that decides it. */
    boolean lit() {
        return face == Face.LIT;
    }

    boolean holding() {
        return this == CHECKING || this == WRITING || this == PROVING || this == WEAK;
    }

    /** The scene a finished presentation must be shown as. */
    static Scene of(CardJob.Result r) {
        switch (r.verdict) {
            case WRITTEN: return WRITTEN;
            case FINISHED: return FINISHED;
            case ALREADY: return ALREADY;
            case READ:
                return r.content == CardJob.Content.LINK ? READ_LINK
                        : r.content == CardJob.Content.BLANK ? READ_BLANK : READ_UNKNOWN;
            case NO_LINK: return NO_LINK;
            case TOO_LONG: return TOO_LONG;
            case UNFAMILIAR: return r.emptyButOccupied ? HIDDEN_DATA : UNFAMILIAR;
            case OTHER_CARD: return OTHER_CARD;
            case PROTECTED: return PROTECTED;
            case UNSUPPORTED: return UNSUPPORTED;
            case MOVED:
                return r.stillUnfinished ? STILL_PARTIAL : r.readOnly ? MOVED_READING : MOVED;
            case INTERRUPTED:
            case WRITE_REFUSED: return PARTIAL;
            case UNCONFIRMED: return UNCONFIRMED;
            case MISMATCH: return SET_ASIDE;
            case IDENTITY_CHANGED: return ASIDE_CHANGED;
            default:
                // What was sent decides the story, not which exception ended it.
                return r.stage == CardJob.Stage.UNTOUCHED ? r.stillUnfinished ? STILL_PARTIAL : PROBLEM
                        : r.stage == CardJob.Stage.WRITING ? PARTIAL : UNCONFIRMED;
        }
    }
}
