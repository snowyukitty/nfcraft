package best.tgs.cardwriter;

import android.nfc.tech.NfcA;

import java.io.IOException;
import java.util.Arrays;
import java.util.List;

/**
 * One card presentation, from first contact to a verified (or honestly
 * unverified) result.
 *
 * The screen renders a {@link Result}; it never decides whether a card was
 * written. Keeping the decision here, without a View in sight, is what lets
 * every branch be exercised on a desktop JVM against a misbehaving card.
 */
final class CardJob {

    enum Verdict {
        // Nothing was written.
        UNSUPPORTED, PROTECTED, READ, NO_LINK, TOO_LONG, UNFAMILIAR, OTHER_CARD, ALREADY, MOVED,
        // Something may have been written.
        INTERRUPTED, WRITE_REFUSED, UNCONFIRMED, MISMATCH, IDENTITY_CHANGED,
        // Internal failure; the stage says whether anything was sent.
        FAILED,
        // Verified by full readback and an unchanged identity.
        WRITTEN, FINISHED;

        /** The only verdicts that may be shown as a completed write. */
        boolean isVerifiedWrite() {
            return this == WRITTEN || this == FINISHED;
        }

        /** Verdicts after which the card must not be handed out. */
        boolean needsCare() {
            return this == INTERRUPTED || this == WRITE_REFUSED || this == UNCONFIRMED
                    || this == MISMATCH || this == IDENTITY_CHANGED;
        }
    }

    /** How far the plan got. It advances before each page is sent. */
    enum Stage { UNTOUCHED, WRITING, COMMITTED }

    enum Content { LINK, BLANK, UNFAMILIAR, OUR_INTERRUPTED_WRITE }

    /**
     * Permission to replace the exact unfamiliar content of one exact card.
     * Another card, or the same card holding something else, does not match.
     */
    static final class Permit {
        private final byte[] uid;
        private final byte[] seen;

        Permit(byte[] uid, byte[] seen) {
            this.uid = uid.clone();
            this.seen = seen.clone();
        }

        boolean isFor(byte[] cardUid) {
            return Arrays.equals(uid, cardUid);
        }

        boolean covers(byte[] cardUid, byte[] content) {
            return Arrays.equals(uid, cardUid) && Arrays.equals(seen, content);
        }
    }

    static final class Request {
        final String link;
        final boolean readOnly;
        final Permit permit;
        final Ndef.Recovery recovery;
        /** The card that started this presentation, as the platform reported it. */
        final byte[] uid;

        Request(byte[] uid, String link, boolean readOnly, Permit permit, Ndef.Recovery recovery) {
            this.uid = uid.clone();
            this.link = link;
            this.readOnly = readOnly;
            this.permit = permit;
            this.recovery = recovery;
        }
    }

    /** Told while the card is still held, when it can still change what the operator does. */
    interface Listener {
        void struggling();

        void progress(int done, int total);

        void checking();
    }

    static final class Result {
        final Verdict verdict;
        final Stage stage;
        /** The link read from the card before anything was written, or null. */
        final String held;
        final Content content;
        final String link;
        /** Null until the card was identified. */
        final Tag21x.Inspection card;
        /** Offered to the operator after UNFAMILIAR; never granted here. */
        final Permit permitOnOffer;
        /** Replaces the caller's record for this card. Null once it is verified. */
        final Ndef.Recovery recovery;
        /** What the link cost; empty when nothing had to be repeated. */
        final String effort;
        /** Diagnostic text for the receipt, in English. Never the headline. */
        final String diagnostic;
        /**
         * Contact was lost before anything new was sent, but this may be the
         * card an earlier write left incomplete, so it must not be called unchanged.
         */
        final boolean stillUnfinished;
        final boolean readOnly;
        /** Reads as empty, yet holds bytes where the link would go. */
        final boolean emptyButOccupied;
        /** Bytes needed and available when the link is too long; else zero. */
        final int needed;

        private Result(CardJob job, Verdict verdict, String diagnostic) {
            this.verdict = verdict;
            this.stage = job.stage;
            this.held = job.held;
            this.content = job.content;
            this.link = job.request.link;
            this.card = job.before;
            this.permitOnOffer = verdict == Verdict.UNFAMILIAR
                    ? new Permit(job.before.uid, job.original) : null;
            this.effort = job.tag == null ? "" : job.tag.effort();
            this.diagnostic = diagnostic == null ? "" : diagnostic;
            this.needed = job.needed;
            this.readOnly = job.request.readOnly;
            this.emptyButOccupied = job.hidden;
            if (verdict == Verdict.MISMATCH || verdict == Verdict.IDENTITY_CHANGED) {
                // Forgetting a failed proof would let the next tap light the lantern.
                Ndef.Recovery failed = job.pending != null ? job.pending : job.recordIsForThisCard()
                        ? job.request.recovery
                        : new Ndef.Recovery(job.before.uid, job.original, job.request.link);
                this.recovery = failed.distrust();
            } else if (verdict.isVerifiedWrite() || verdict == Verdict.ALREADY) {
                // Finishing one card says nothing about another left unfinished.
                this.recovery = job.recordIsForThisCard() ? null : job.request.recovery;
            } else {
                this.recovery = job.stage == Stage.UNTOUCHED ? job.request.recovery
                        : job.pending.changedNothing() ? null : job.pending;
            }
            this.stillUnfinished = (verdict == Verdict.MOVED || verdict == Verdict.FAILED)
                    && job.stage == Stage.UNTOUCHED && job.request.recovery != null
                    && (job.before == null || job.recordIsForThisCard());
        }
    }

    private final Request request;
    private final Listener listener;
    private Stage stage = Stage.UNTOUCHED;
    private Tag21x tag;
    private Tag21x.Inspection before;
    private byte[] original;
    private String held;
    private Content content;
    private int needed;
    private boolean hidden;
    private Ndef.Recovery pending;

    private CardJob(Request request, Listener listener) {
        this.request = request;
        this.listener = listener;
    }

    /** Runs one presentation. Never throws: every way it can end is a Result. */
    static Result run(NfcA nfcA, Request request, Listener listener) {
        CardJob job = new CardJob(request, listener);
        try {
            job.tag = Tag21x.open(nfcA);
            job.tag.watch(listener::struggling);
            return job.handle();
        } catch (Tag21x.Refusal refusal) {
            // The same card answered GET_VERSION correctly before the write.
            return job.end(job.stage == Stage.UNTOUCHED ? Verdict.UNSUPPORTED
                    : Verdict.IDENTITY_CHANGED, refusal.getMessage());
        } catch (Tag21x.Rejected e) {
            return job.end(job.stage == Stage.UNTOUCHED ? Verdict.MOVED : Verdict.WRITE_REFUSED,
                    describe(e));
        } catch (IOException e) {
            // Every exchange has already been retried and the link
            // re-established where it could be, so the card really is gone.
            // What that means depends on how far the plan got: "tap it again"
            // is only the whole story before the first page went out.
            return job.end(job.stage == Stage.COMMITTED ? Verdict.UNCONFIRMED
                    : job.stage == Stage.WRITING ? Verdict.INTERRUPTED : Verdict.MOVED, describe(e));
        } catch (RuntimeException e) {
            return job.end(Verdict.FAILED, describe(e));
        } finally {
            try {
                nfcA.close();
            } catch (IOException | RuntimeException ignored) {
                // Closing a card that already left the field is not a failure.
            }
        }
    }

    private Result handle() throws IOException, Tag21x.Refusal {
        before = tag.inspect();
        if (!Arrays.equals(request.uid, before.uid)) {
            // The link dropped during the very first look and another card
            // answered. It may be a fine card, but it is not this presentation.
            return end(Verdict.MOVED, "Another card answered.");
        }
        String problem = before.unsafe();
        if (problem != null) {
            return end(Verdict.PROTECTED, problem);
        }
        if (recordIsForThisCard() && request.recovery.distrusted() && !request.readOnly) {
            return end(Verdict.MISMATCH, "This card failed its check earlier in this session.");
        }
        original = tag.readArea();
        held = Ndef.decodeArea(original);
        boolean blank = Ndef.isEmpty(original, before.profile.capacity);
        content = held != null ? Content.LINK : blank ? Content.BLANK : Content.UNFAMILIAR;
        if (request.readOnly) {
            return end(Verdict.READ, null);
        }
        if (Ndef.validate(request.link) != null) {
            return end(Verdict.NO_LINK, Ndef.validate(request.link));
        }
        byte[] area;
        try {
            area = Ndef.encodeArea(request.link, before.profile, original);
        } catch (IllegalArgumentException e) {
            needed = Ndef.areaLength(request.link, original);
            return end(Verdict.TOO_LONG, e.getMessage());
        }
        // The operator approved replacing one card. A different one, even a
        // blank one, is not what they were asked to hold.
        if (request.permit != null && !request.permit.isFor(before.uid)) {
            return end(Verdict.OTHER_CARD, null);
        }
        if (request.link.equals(held)) {
            // Shown as proven, so it is held to the same proof as a write.
            if (recordIsForThisCard() && !Arrays.equals(original, completed(request.recovery))) {
                return end(Verdict.MISMATCH, "The link reads back, but other bytes changed during the earlier write.");
            }
            if (!tag.inspect().sameAs(before)) {
                return end(Verdict.IDENTITY_CHANGED, "Identity or protected configuration changed while reading.");
            }
            return end(Verdict.ALREADY, null);
        }

        // Resume only what this app can attribute to its own recorded
        // operation on this very card, page by page.
        // A new permission is about what the operator just saw, so it is judged
        // on its own and never combined with an older record.
        boolean resuming = request.permit == null && request.recovery != null
                && request.recovery.matches(before.uid, request.link, original);
        if (resuming) {
            content = Content.OUR_INTERRUPTED_WRITE;
        } else if (request.permit == null || !request.permit.covers(before.uid, original)) {
            // An empty message can hide someone's bytes in the region about to
            // be written, so "blank" is not by itself permission to write.
            hidden = Ndef.hidesDataUnderEmptyTlv(original, area.length);
            if (content == Content.UNFAMILIAR || hidden) {
                content = Content.UNFAMILIAR;
                return end(Verdict.UNFAMILIAR, null);
            }
            if (request.permit != null) {
                // Same card, but not the content the operator agreed to replace.
                return end(Verdict.OTHER_CARD, "The card's content changed after it was approved.");
            }
        }

        // The record keeps the area from before the first attempt, so a card
        // torn twice still resolves against its real previous content.
        pending = resuming ? request.recovery.resumedFrom(original)
                : new Ndef.Recovery(before.uid, original, request.link);

        // Only pages that would change are sent, so the second tap after a
        // torn write is short. The stage moves before each attempt: a write
        // that threw may still have reached the tag.
        List<Ndef.Step> plan = Ndef.writePlan(request.link, original, before.profile);
        listener.progress(0, plan.size());
        for (int i = 0; i < plan.size(); i++) {
            stage = Stage.WRITING;
            pending.attempt(plan.get(i));
            try {
                tag.writePage(plan.get(i).page, plan.get(i).data);
            } catch (IOException e) {
                if (!tag.writeInDoubt()) pending.refused();
                throw e;
            }
            pending.landed();
            if (i == plan.size() - 1) {
                stage = Stage.COMMITTED;
            }
            listener.progress(i + 1, plan.size());
        }

        // The write is not the evidence. The readback of the whole advertised
        // area is, with the preserved tail beyond what was written and an
        // unchanged identity and configuration.
        listener.checking();
        byte[] expected = original.clone();
        System.arraycopy(area, 0, expected, 0, area.length);
        if (!Arrays.equals(tag.readArea(), expected)) {
            return end(Verdict.MISMATCH, "Full readback differs from the intended write and preserved tail.");
        }
        if (!tag.inspect().sameAs(before)) {
            return end(Verdict.IDENTITY_CHANGED, "Identity or protected configuration changed during the write.");
        }
        return end(resuming ? Verdict.FINISHED : Verdict.WRITTEN, null);
    }

    /** What the card must hold, byte for byte, if the recorded write is complete. */
    private byte[] completed(Ndef.Recovery record) {
        byte[] whole = record.original.clone();
        byte[] area = Ndef.encodeArea(record.target, before.profile, record.original);
        System.arraycopy(area, 0, whole, 0, area.length);
        return whole;
    }

    private boolean recordIsForThisCard() {
        return request.recovery != null && before != null
                && Arrays.equals(request.recovery.uid, before.uid);
    }

    private Result end(Verdict verdict, String diagnostic) {
        return new Result(this, verdict, diagnostic);
    }

    private static String describe(Throwable e) {
        String message = e.getMessage();
        return message == null || message.isEmpty() ? e.getClass().getSimpleName() : message;
    }
}
