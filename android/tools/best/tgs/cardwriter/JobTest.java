package best.tgs.cardwriter;

import android.nfc.tech.NfcA;

import java.io.IOException;
import java.util.Arrays;

/**
 * Whole presentations against simulated cards, including the two that matter
 * most: a different card answering after a reconnect, and someone else's data
 * that happens to look like an interrupted write.
 */
public final class JobTest {
    private static int checks;
    private static final String LINK = "https://example.com/new";
    private static final CardJob.Listener QUIET = new CardJob.Listener() {
        public void struggling() { }
        public void progress(int done, int total) { }
        public void checking() { }
    };

    public static void main(String[] args) {
        for (TagProfile p : new TagProfile[]{TagProfile.NTAG213, TagProfile.NTAG215, TagProfile.NTAG216}) {
            ordinary(p);
            everyInterruptionIsHonestAndResumable(p);
            foreignStagedHeaderIsNeverResumed(p);
            permitIsForOneCardAndOneContent(p);
            swappedCardIsNeverWritten(p);
            alreadyIsProvenToo(p);
            othersWorkIsNeverResumed(p);
        }
        System.out.println("PASS: " + checks + " whole-presentation assertions.");
    }

    private static CardJob.Result tap(Field field, String link, boolean readOnly,
                                      CardJob.Permit permit, Ndef.Recovery recovery) {
        field.exchanges = 0;
        return CardJob.run(field, new CardJob.Request(field.card.uid(), link, readOnly, permit, recovery), QUIET);
    }

    private static void ordinary(TagProfile p) {
        SimCard card = new SimCard(p, 1);
        Field f = new Field(card);
        CardJob.Result r = tap(f, LINK, true, null, null);
        is(CardJob.Verdict.READ, r.verdict); is(CardJob.Content.BLANK, r.content); is(0, card.writes);
        r = tap(f, "", false, null, null);
        is(CardJob.Verdict.NO_LINK, r.verdict); is(0, card.writes);
        r = tap(f, LINK, false, null, null);
        is(CardJob.Verdict.WRITTEN, r.verdict); is(null, r.recovery); is(LINK, Ndef.decodeArea(card.area()));
        int writes = card.writes;
        r = tap(f, LINK, false, null, null);
        is(CardJob.Verdict.ALREADY, r.verdict); is(writes, card.writes);
        r = tap(f, "https://example.com/other", false, null, null);
        is(CardJob.Verdict.WRITTEN, r.verdict); is(LINK, r.held);
        if (p == TagProfile.NTAG213) {
            String longest = "https://example.com/" + "x".repeat(120);
            writes = card.writes;
            r = tap(f, longest, false, null, null);
            is(CardJob.Verdict.TOO_LONG, r.verdict); is(writes, card.writes); ok(r.needed > p.capacity);
        }
        SimCard locked = new SimCard(p, 1); locked.memory[10] = 1;
        is(CardJob.Verdict.PROTECTED, tap(new Field(locked), LINK, false, null, null).verdict); is(0, locked.writes);
        SimCard alien = new SimCard(p, 1); alien.version[4] = 2;
        is(CardJob.Verdict.UNSUPPORTED, tap(new Field(alien), LINK, false, null, null).verdict); is(0, alien.writes);
        SimCard stubborn = new SimCard(p, 1); stubborn.nak = true;
        is(CardJob.Verdict.WRITE_REFUSED, tap(new Field(stubborn), LINK, false, null, null).verdict);
    }

    /** Pull the card away after every possible exchange, then tap it again. */
    private static void everyInterruptionIsHonestAndResumable(TagProfile p) {
        Field whole = new Field(new SimCard(p, 1));
        tap(whole, LINK, false, null, null);
        for (int cut = 0; cut < whole.exchanges; cut++) {
            SimCard card = new SimCard(p, 1);
            byte[] blank = card.memory.clone();
            Field f = new Field(card); f.dieAfter = cut;
            CardJob.Result r = tap(f, LINK, false, null, null);
            ok(!r.verdict.isVerifiedWrite());
            if (r.verdict == CardJob.Verdict.MOVED) ok(Arrays.equals(blank, card.memory));
            else ok(r.recovery != null && r.verdict.needsCare());
            if (r.recovery != null) {
                // A second tap that fails early must not call this card unchanged,
                // and finishing another card must not forget this one.
                f.dieAfter = 0;
                CardJob.Result brief = tap(f, LINK, false, null, r.recovery);
                is(CardJob.Verdict.MOVED, brief.verdict); ok(brief.stillUnfinished); ok(brief.recovery == r.recovery);
                ok(tap(new Field(new SimCard(p, 5)), LINK, false, null, r.recovery).recovery == r.recovery);
            }
            f.dieAfter = -1;
            CardJob.Result again = tap(f, LINK, false, null, r.recovery);
            ok(again.verdict.isVerifiedWrite() || again.verdict == CardJob.Verdict.ALREADY);
            is(LINK, Ndef.decodeArea(card.area()));
            is(null, again.recovery);
        }
    }

    private static void foreignStagedHeaderIsNeverResumed(TagProfile p) {
        SimCard card = new SimCard(p, 1);
        byte[] blank = card.area();
        Ndef.Step staged = Ndef.writePlan(LINK, blank, p).get(0);
        System.arraycopy(staged.data, 0, card.memory, staged.page * 4, 4);
        card.memory[40] = 42; // Someone else's byte inside the region to be written.
        CardJob.Result r = tap(new Field(card), LINK, false, null, null);
        is(CardJob.Verdict.UNFAMILIAR, r.verdict); is(0, card.writes);
        r = tap(new Field(card), LINK, false, null, staged(card, blank));
        is(CardJob.Verdict.UNFAMILIAR, r.verdict); is(0, card.writes);
        // The right pages on another card, or for another link, are not ours either.
        card.memory[40] = blank[40 - 16];
        is(CardJob.Verdict.UNFAMILIAR, tap(new Field(card), LINK, false, null,
                staged(new SimCard(p, 9), blank)).verdict);
        is(CardJob.Verdict.UNFAMILIAR, tap(new Field(card), "https://example.com/z", false, null,
                staged(card, blank)).verdict);
        is(0, card.writes);
        is(CardJob.Verdict.FINISHED, tap(new Field(card), LINK, false, null,
                staged(card, blank)).verdict);
    }

    /** The record of a write whose first page landed and nothing else was sent. */
    private static Ndef.Recovery staged(SimCard card, byte[] before) {
        Ndef.Recovery record = new Ndef.Recovery(card.uid(), before, LINK);
        record.attempt(Ndef.writePlan(LINK, before, card.p).get(0));
        record.landed();
        return record;
    }

    /** Other people write cards too. Only pages this app sent can be its own work. */
    private static void othersWorkIsNeverResumed(TagProfile p) {
        SimCard card = new SimCard(p, 1);
        byte[] first = Ndef.encodeArea("https://example.com/a", p, card.area());
        System.arraycopy(first, 0, card.memory, 16, first.length);
        int prefix = 16 + (p == TagProfile.NTAG213 ? 5 : 0) + 6;
        is(4, (int) card.memory[prefix]);
        card.memory[prefix] = 3; // http://, which this app does not write or recognise
        String target = "https://example.com/b";
        CardJob.Permit ok = tap(new Field(card), target, false, null, null).permitOnOffer;
        card.nak = true;
        CardJob.Result refused = tap(new Field(card), target, false, ok, null);
        is(CardJob.Verdict.WRITE_REFUSED, refused.verdict);
        card.nak = false; card.writes = 0;
        byte[] theirs = Ndef.encodeArea(target, p, card.area());
        System.arraycopy(theirs, 0, card.memory, 16, theirs.length);
        card.memory[prefix] = 3; // http://example.com/b, from another writer
        is(CardJob.Verdict.UNFAMILIAR, tap(new Field(card), target, false, null, refused.recovery).verdict);
        is(0, card.writes);
        // Even an emptied header, which looks just like this app's first page.
        System.arraycopy(first, 0, card.memory, 16, first.length);
        card.memory[prefix] = 3;
        card.memory[prefix - 5] = 0;
        ok(refused.recovery == null);
        ok(tap(new Field(card), target, false, null, refused.recovery).verdict != CardJob.Verdict.FINISHED);
        is(0, card.writes);
        System.arraycopy(theirs, 0, card.memory, 16, theirs.length);
        card.memory[prefix] = 3;
        // A newer permission is never widened by the older record.
        CardJob.Permit newer = tap(new Field(card), target, false, null, refused.recovery).permitOnOffer;
        System.arraycopy(first, 0, card.memory, 16, first.length); // https://example.com/a
        is(CardJob.Verdict.OTHER_CARD, tap(new Field(card), target, false, newer, refused.recovery).verdict);
        is(0, card.writes);
    }

    private static void permitIsForOneCardAndOneContent(TagProfile p) {
        SimCard card = new SimCard(p, 1); card.memory[24] = 9; card.memory[36] = 7;
        if (p != TagProfile.NTAG213) card.memory[16] = 0x55;
        CardJob.Result r = tap(new Field(card), LINK, false, null, null);
        is(CardJob.Verdict.UNFAMILIAR, r.verdict); ok(r.permitOnOffer != null); is(0, card.writes);
        SimCard blank = new SimCard(p, 3);
        is(CardJob.Verdict.OTHER_CARD, tap(new Field(blank), LINK, false, r.permitOnOffer, null).verdict);
        is(0, blank.writes);
        SimCard twin = new SimCard(p, 2); System.arraycopy(card.memory, 16, twin.memory, 16, p.capacity);
        is(CardJob.Verdict.OTHER_CARD, tap(new Field(twin), LINK, false, r.permitOnOffer, null).verdict);
        is(0, twin.writes);
        card.memory[36] = 8;
        is(CardJob.Verdict.UNFAMILIAR, tap(new Field(card), LINK, false, r.permitOnOffer, null).verdict);
        is(0, card.writes);
        card.memory[36] = 7;
        // Approved content replaced by a perfectly ordinary link: not what was approved.
        byte[] approved = card.memory.clone();
        System.arraycopy(Ndef.encodeArea("https://example.com/theirs", p), 0, card.memory, 16,
                Ndef.encodeArea("https://example.com/theirs", p).length);
        is(CardJob.Verdict.OTHER_CARD, tap(new Field(card), LINK, false, r.permitOnOffer, null).verdict);
        is(0, card.writes);
        System.arraycopy(approved, 0, card.memory, 0, approved.length);
        // A refused first page leaves the card as it was, so it needs permission again.
        card.nak = true;
        CardJob.Result refused = tap(new Field(card), LINK, false, r.permitOnOffer, null);
        is(CardJob.Verdict.WRITE_REFUSED, refused.verdict);
        card.nak = false; card.writes = 0;
        is(CardJob.Verdict.UNFAMILIAR, tap(new Field(card), LINK, false, null, refused.recovery).verdict);
        is(0, card.writes);
        is(CardJob.Verdict.WRITTEN, tap(new Field(card), LINK, false, r.permitOnOffer, null).verdict);
    }

    /** "Already there" lights the lantern, so it needs the same proof as a write. */
    private static void alreadyIsProvenToo(TagProfile p) {
        SimCard card = new SimCard(p, 1);
        byte[] blank = card.area();
        tap(new Field(card), LINK, false, null, null);
        Ndef.Recovery record = new Ndef.Recovery(card.uid(), blank, LINK);
        is(CardJob.Verdict.ALREADY, tap(new Field(card), LINK, false, null, record).verdict);
        card.memory[16 + p.capacity - 1] ^= 1; // a byte this app promised to preserve
        CardJob.Result bad = tap(new Field(card), LINK, false, null, record);
        is(CardJob.Verdict.MISMATCH, bad.verdict);
        // Asking again does not make it better.
        is(CardJob.Verdict.MISMATCH, tap(new Field(card), LINK, false, null, bad.recovery).verdict);
        is(CardJob.Verdict.READ, tap(new Field(card), LINK, true, null, bad.recovery).verdict);
        card.memory[16 + p.capacity - 1] ^= 1;
        Field f = new Field(card);
        tap(f, LINK, false, null, null);
        for (int cut = 0; cut < f.exchanges; cut++) {
            Field g = new Field(card); g.dieAfter = cut;
            is(CardJob.Verdict.MOVED, tap(g, LINK, false, null, null).verdict);
        }
    }

    /** At every exchange, lose the link twice and have another card answer the reconnect. */
    private static void swappedCardIsNeverWritten(TagProfile p) {
        Field whole = new Field(new SimCard(p, 1));
        tap(whole, LINK, false, null, null);
        for (int cut = 0; cut < whole.exchanges; cut++) {
            SimCard first = new SimCard(p, 1);
            SimCard second = new SimCard(p, 2);
            byte[] before = second.memory.clone();
            Field f = new Field(first); f.swapAt = cut; f.other = second;
            CardJob.Result r = tap(f, LINK, false, null, null);
            if (first.writes > 0) {
                ok(Arrays.equals(before, second.memory));
                ok(!r.verdict.isVerifiedWrite());
            } else {
                // Even inside the very first look, the presentation belongs to
                // the card that started it.
                ok(Arrays.equals(before, second.memory));
                ok(!r.verdict.isVerifiedWrite());
            }
        }
    }

    private static void is(Object expected, Object actual) {
        if (expected == null ? actual != null : !expected.equals(actual))
            throw new AssertionError("expected " + expected + ", got " + actual);
        checks++;
    }

    private static void ok(boolean value) {
        if (!value) throw new AssertionError();
        checks++;
    }

    /** What the antenna sees: one card at a time, and possibly not the same one. */
    private static final class Field extends NfcA {
        SimCard card;
        SimCard other;
        int exchanges;
        int dieAfter = -1;
        int swapAt = -1;
        private int lost;

        Field(SimCard card) { this.card = card; }

        @Override public void connect() throws IOException {
            if (lost > 0 && other != null) { card = other; other = null; lost = 0; swapAt = -1; }
        }

        @Override public byte[] transceive(byte[] command) throws IOException {
            if (dieAfter >= 0 && exchanges >= dieAfter) throw new IOException("Card gone.");
            if (swapAt >= 0 && exchanges >= swapAt) { lost++; throw new IOException("Link lost."); }
            exchanges++;
            return card.answer(command);
        }
    }

    private JobTest() { }
}
