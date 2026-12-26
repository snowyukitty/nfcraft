package app.nfcraft;

import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.nfc.NfcAdapter;
import android.nfc.tech.NfcA;
import android.os.Looper;
import android.view.View;
import android.widget.EditText;
import android.widget.RadioButton;
import android.widget.TextView;

import java.io.IOException;
import java.util.Arrays;

import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.GraphicsMode;
import org.robolectric.annotation.Implementation;
import org.robolectric.annotation.Implements;
import org.robolectric.shadow.api.Shadow;
import org.robolectric.shadows.ShadowAlertDialog;

import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;

/**
 * The real activity writing simulated cards through the real engine. What the
 * screen says is checked against what the card then holds.
 */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = {28, 36}, shadows = {CardFlowTest.Antenna.class, CardFlowTest.Connection.class})
public class CardFlowTest {
    private static final String LINK = "https://example.com/portfolio";
    private static SimCard card;
    private static int budget;
    private static Runnable during;

    @Implements(NfcA.class)
    public static class Antenna extends Connection {
        @Implementation protected void setTimeout(int millis) { }
        @Implementation protected int getMaxTransceiveLength() { return 253; }
        @Implementation protected byte[] transceive(byte[] command) throws IOException {
            if (budget == 0) throw new IOException("Card gone.");
            budget--;
            if (during != null) { Runnable once = during; during = null; once.run(); }
            return card.answer(command);
        }
    }

    @Implements(className = "android.nfc.tech.BasicTagTechnology")
    public static class Connection {
        @Implementation protected void connect() { }
        @Implementation protected void close() { }
    }

    private SharedPreferences prefs;

    @Before public void fixture() {
        MainActivity.forgetSession();
        during = null;
        prefs = RuntimeEnvironment.getApplication().getSharedPreferences("card-writer", Context.MODE_PRIVATE);
        prefs.edit().clear().putString("url", LINK).commit();
        shadowOf(RuntimeEnvironment.getApplication().getPackageManager())
                .setSystemFeature(android.content.pm.PackageManager.FEATURE_NFC, true);
        org.robolectric.shadows.ShadowNfcAdapter.setNfcHardwareExists(true);
        shadowOf(NfcAdapter.getDefaultAdapter(RuntimeEnvironment.getApplication())).setEnabled(true);
    }

    private static void tap(MainActivity a, SimCard next, int exchanges) {
        card = next;
        budget = exchanges;
        CardJob.Request job = a.admit(next.uid());
        assertNotNull("admission", job);
        try {
            a.present(Shadow.newInstanceOf(NfcA.class), job);
        } finally {
            a.release();
        }
        idle();
    }

    private static ScanGate gate(MainActivity activity) {
        try {
            java.lang.reflect.Field field = MainActivity.class.getDeclaredField("scanGate");
            field.setAccessible(true);
            return (ScanGate) field.get(activity);
        } catch (ReflectiveOperationException e) {
            throw new AssertionError(e);
        }
    }

    private static void idle() { shadowOf(Looper.getMainLooper()).idle(); }

    private static void click(int button) {
        ShadowAlertDialog.getLatestAlertDialog().getButton(button).performClick();
        idle();
    }

    private static String text(MainActivity a, int id) { return ((TextView) a.findViewById(id)).getText().toString(); }

    private static void says(MainActivity a, int headline) {
        assertEquals(text(a, R.id.evidence), a.getString(headline), text(a, R.id.headline));
        assertTrue(a.findViewById(R.id.status).getContentDescription().toString().startsWith(a.getString(headline)));
    }

    private static boolean visible(MainActivity a, int id) { return a.findViewById(id).getVisibility() == View.VISIBLE; }

    private static SimCard foreign(int serial) {
        SimCard c = new SimCard(TagProfile.NTAG215, serial);
        c.memory[16] = 0x55; c.memory[24] = 9;
        return c;
    }

    private static ActivityController<MainActivity> open() {
        return Robolectric.buildActivity(MainActivity.class).setup();
    }

    @Test public void writesProvesAndCountsDistinctCards() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            says(a, R.string.ready_write_title);
            assertFalse(visible(a, R.id.tally));
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, -1);
            says(a, R.string.written_title);
            assertEquals(LINK, Ndef.decodeArea(one.area()));
            assertEquals("1 card done", text(a, R.id.counter));
            int writes = one.writes;
            tap(a, one, -1); // still resting on the phone
            says(a, R.string.written_title);
            assertEquals(writes, one.writes);
            tap(a, new SimCard(TagProfile.NTAG213, 2), -1);
            assertEquals("2 cards done", text(a, R.id.counter));
            tap(a, one, -1);
            says(a, R.string.already_title);
            assertEquals("2 cards done", text(a, R.id.counter));
        }
    }

    @Test public void noInterruptionIsEverCalledUnchangedOnceSomethingWasSent() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            for (int cut = 0; cut < 60; cut++) {
                MainActivity.forgetSession();
                SimCard one = new SimCard(TagProfile.NTAG213, 1);
                byte[] before = one.memory.clone();
                tap(a, one, cut);
                String said = text(a, R.id.headline);
                if (said.equals(a.getString(R.string.written_title))) break;
                if (said.equals(a.getString(R.string.moved_title))) {
                    // "Nothing was written" has to be literally true.
                    assertArrayEquals(before, one.memory);
                    continue;
                }
                assertTrue(said, said.equals(a.getString(R.string.partial_title))
                        || said.equals(a.getString(R.string.unconfirmed_title)));
                tap(a, one, 0);
                says(a, R.string.still_partial_title);
                tap(a, one, -1);
                // When not even the first page arrived, it is simply written.
                assertTrue(text(a, R.id.headline).equals(a.getString(R.string.finished_title))
                        || text(a, R.id.headline).equals(a.getString(R.string.written_title))
                        || text(a, R.id.headline).equals(a.getString(R.string.already_title)));
                assertEquals(LINK, Ndef.decodeArea(one.area()));
                assertEquals("1 card done", text(a, R.id.counter));
            }
            says(a, R.string.written_title);
        }
    }

    @Test public void aFinishedCardLeavesTheCountWhileItsRewritingIsUnproven() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            SimCard one = new SimCard(TagProfile.NTAG215, 41);
            tap(a, one, -1);
            assertEquals("1 card done", text(a, R.id.counter));
            a.findViewById(R.id.linkTag).performClick();
            ((EditText) a.findViewById(R.id.url)).setText("https://example.org/another-place-entirely");
            a.findViewById(R.id.saveUrl).performClick();
            idle();
            tap(a, one, 16);
            says(a, R.string.partial_title);
            assertFalse(visible(a, R.id.tally));
            tap(a, one, -1);
            says(a, R.string.finished_title);
            assertEquals("1 card done", text(a, R.id.counter));
        }
    }

    @Test public void replacingUnfamiliarContentIsOneCardOnceAndNeverSurvivesLeaving() {
        prefs.edit().putBoolean("allow_unknown", true).commit();
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            assertFalse("the old session-wide switch is gone", prefs.contains("allow_unknown"));
            SimCard mine = foreign(1);
            byte[] before = mine.memory.clone();
            tap(a, mine, -1);
            says(a, R.string.unfamiliar_title);
            assertEquals(0, mine.writes);

            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_NEGATIVE);
            tap(a, mine, -1);
            says(a, R.string.unfamiliar_title);

            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            says(a, R.string.wait_same_title);
            c.pause().resume();
            idle();
            says(a, R.string.ready_write_title);
            tap(a, mine, -1);
            says(a, R.string.unfamiliar_title);

            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            SimCard other = foreign(2);
            tap(a, other, -1);
            says(a, R.string.other_card_title);
            assertEquals(0, other.writes);
            tap(a, mine, -1);
            says(a, R.string.unfamiliar_title);
            assertArrayEquals(before, mine.memory);

            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            shadowOf(Looper.getMainLooper()).idleFor(java.time.Duration.ofSeconds(61));
            says(a, R.string.ready_write_title);
            tap(a, mine, -1);
            says(a, R.string.unfamiliar_title);

            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            tap(a, mine, 0); // pulled away before use: the permission still stands
            tap(a, mine, -1);
            says(a, R.string.written_title);
            SimCard next = foreign(3);
            tap(a, next, -1);
            says(a, R.string.unfamiliar_title);
            assertEquals(0, next.writes);
        }
    }

    @Test public void halfTypedLinkIsNeverATarget() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            a.findViewById(R.id.linkTag).performClick();
            says(a, R.string.editing_title);
            EditText field = a.findViewById(R.id.url);
            field.setText("https://example.co");
            assertFalse(gate(a).beginScan());
            assertEquals(LINK, prefs.getString("url", ""));
            field.setText("http://example.com");
            a.findViewById(R.id.saveUrl).performClick();
            says(a, R.string.editing_title);
            assertEquals(a.getString(R.string.problem_https), text(a, R.id.urlProblem));
            a.onBackPressed();
            idle();
            says(a, R.string.ready_write_title);
            assertEquals(LINK, prefs.getString("url", ""));
            a.findViewById(R.id.linkTag).performClick();
            field.setText("example.org/new");
            a.findViewById(R.id.saveUrl).performClick();
            idle();
            assertEquals("https://example.org/new", prefs.getString("url", ""));
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, -1);
            assertEquals("https://example.org/new", Ndef.decodeArea(one.area()));
        }
    }

    @Test public void nothingCanBeChangedWhileACardIsRunning() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            during = () -> {
                a.findViewById(R.id.modeRead).performClick();
                a.findViewById(R.id.linkTag).performClick();
                a.findViewById(R.id.help).performClick();
            };
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, -1);
            says(a, R.string.written_title);
            assertTrue(((RadioButton) a.findViewById(R.id.modeWrite)).isChecked());
            assertFalse(prefs.getBoolean("inspect_only", false));
            assertNull(ShadowAlertDialog.getLatestAlertDialog());
            assertEquals(View.GONE, a.findViewById(R.id.url).getVisibility());
        }
    }

    @Test public void readingNeverWritesAndUsingItsLinkStaysInRead() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, -1);
            int writes = one.writes;
            a.findViewById(R.id.linkTag).performClick();
            ((EditText) a.findViewById(R.id.url)).setText("https://example.org/mine");
            a.findViewById(R.id.saveUrl).performClick();
            a.findViewById(R.id.modeRead).performClick();
            tap(a, one, -1);
            says(a, R.string.read_link_title);
            assertEquals(LINK, text(a, R.id.linkShown));
            assertEquals("https://example.org/mine", prefs.getString("url", ""));
            assertTrue(visible(a, R.id.readActions));
            a.findViewById(R.id.primaryAction).performClick();
            idle();
            assertEquals(LINK, prefs.getString("url", ""));
            assertTrue(((RadioButton) a.findViewById(R.id.modeRead)).isChecked());
            assertEquals(writes, one.writes);
            a.findViewById(R.id.primaryAction).performClick(); // Switch to Write
            assertTrue(((RadioButton) a.findViewById(R.id.modeWrite)).isChecked());
        }
    }

    @Test public void changingTheLinkOfAnUnfinishedCardAsksFirst() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, 16);
            says(a, R.string.partial_title);
            for (int button : new int[]{AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_POSITIVE}) {
                a.findViewById(R.id.linkTag).performClick();
                ((EditText) a.findViewById(R.id.url)).setText("https://example.org/other");
                a.findViewById(R.id.saveUrl).performClick();
                assertEquals(LINK, prefs.getString("url", ""));
                click(button);
            }
            assertEquals("https://example.org/other", prefs.getString("url", ""));
        }
    }

    @Test public void doneNeverReopensScanningWithTheOldLink() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            // A card resting on the phone is reported the instant reader mode returns.
            shadowOf(Looper.getMainLooper()).idle();
            a.findViewById(R.id.linkTag).performClick();
            ((EditText) a.findViewById(R.id.url)).setText("https://example.org/new");
            java.util.List<String> admitted = new java.util.ArrayList<>();
            Thread field = new Thread(() -> {
                long end = System.nanoTime() + 3_000_000_000L;
                while (System.nanoTime() < end) {
                    CardJob.Request job = a.admit(new byte[7]);
                    if (job != null) { admitted.add(job.link); return; }
                }
            });
            field.start();
            a.findViewById(R.id.saveUrl).performClick();
            field.join();
            assertEquals(java.util.Collections.singletonList("https://example.org/new"), admitted);
            a.release();
        } catch (InterruptedException e) {
            throw new AssertionError(e);
        }
    }

    @Test public void anAdmittedCardKeepsItsPermissionAcrossAPause() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            tap(a, foreign(1), -1);
            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            SimCard blank = new SimCard(TagProfile.NTAG215, 2);
            CardJob.Request job = a.admit(blank.uid());
            c.pause();
            card = blank;
            budget = -1;
            a.present(Shadow.newInstanceOf(NfcA.class), job);
            a.release();
            assertEquals("still limited to the approved card", 0, blank.writes);
        }
    }

    @Test public void aRecreatedScreenStillTellsHowTheCardEnded() {
        try (ActivityController<MainActivity> c = open()) {
            MainActivity old = c.get();
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            card = one;
            budget = 16;
            CardJob.Request job = old.admit(one.uid());
            c.recreate();
            c.newIntent(new android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(android.content.Intent.EXTRA_TEXT, "https://example.org/shared"));
            assertNull(ShadowAlertDialog.getLatestAlertDialog());
            old.present(Shadow.newInstanceOf(NfcA.class), job);
            old.release();
            idle();
            says(c.get(), R.string.partial_title);
            assertTrue("the waiting share is asked about now",
                    ShadowAlertDialog.getLatestAlertDialog().isShowing());
            assertEquals(LINK, prefs.getString("url", ""));
        }
    }

    @Test public void nfcStateAndMissingLinkAreSaidPlainly() {
        prefs.edit().putString("url", "").commit();
        try (ActivityController<MainActivity> c = open()) {
            MainActivity a = c.get();
            says(a, R.string.no_link_title);
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, -1);
            says(a, R.string.no_link_title);
            assertEquals(0, one.writes);
            shadowOf(NfcAdapter.getDefaultAdapter(a)).setEnabled(false);
            a.sendBroadcast(new android.content.Intent(NfcAdapter.ACTION_ADAPTER_STATE_CHANGED));
            idle();
            says(a, R.string.nfc_off_title);
        }
    }

    // ---- Pictures for review ----------------------------------------------

    private static void picture(MainActivity a, String name, int w, int h) throws Exception {
        idle();
        ((StageView) a.findViewById(R.id.scene)).freezeAt(60_000);
        a.findViewById(R.id.scroll).setVerticalScrollBarEnabled(false); // it fades on a phone
        View v = a.getWindow().getDecorView();
        for (int pass = 0; pass < 2; pass++) {
            v.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY));
            v.layout(0, 0, w, h);
            idle();
        }
        android.graphics.Bitmap b = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888);
        v.draw(new android.graphics.Canvas(b));
        java.io.File dir = new java.io.File("build/reports/visual/flow");
        dir.mkdirs();
        try (java.io.FileOutputStream out = new java.io.FileOutputStream(new java.io.File(dir, name + ".png"))) {
            b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out);
        }
    }

    private void gallery(String prefix, int w, int h) throws Exception {
        try (ActivityController<MainActivity> c = open().visible()) {
            MainActivity a = c.get();
            picture(a, prefix + "01-ready", w, h);
            SimCard one = new SimCard(TagProfile.NTAG215, 1);
            tap(a, one, 16);
            picture(a, prefix + "02-partial", w, h);
            tap(a, one, -1);
            a.findViewById(R.id.details).performClick();
            picture(a, prefix + "03-finished-details", w, h);
            tap(a, foreign(2), -1);
            picture(a, prefix + "04-unfamiliar", w, h);
            a.findViewById(R.id.primaryAction).performClick();
            click(AlertDialog.BUTTON_POSITIVE);
            picture(a, prefix + "05-wait-same", w, h);
            for (int i = 3; i < 16; i++) tap(a, new SimCard(TagProfile.NTAG215, i), -1);
            tap(a, new SimCard(TagProfile.NTAG215, 16), -1);
            picture(a, prefix + "06-written", w, h);
            SimCard locked = new SimCard(TagProfile.NTAG215, 20); locked.memory[10] = 1;
            tap(a, locked, -1);
            picture(a, prefix + "07-protected", w, h);
            a.findViewById(R.id.modeRead).performClick();
            tap(a, one, -1);
            picture(a, prefix + "08-read", w, h);
            a.findViewById(R.id.modeWrite).performClick();
            a.findViewById(R.id.linkTag).performClick();
            ((EditText) a.findViewById(R.id.url)).setText("https://example.com/" + "a-longer-page/".repeat(9));
            picture(a, prefix + "09-editing", w, h);
            a.findViewById(R.id.saveUrl).performClick();
            tap(a, new SimCard(TagProfile.NTAG213, 21), -1);
            picture(a, prefix + "10-too-long", w, h);
        }
        MainActivity.forgetSession();
        prefs.edit().putString("url", "").putBoolean("inspect_only", false).commit();
        try (ActivityController<MainActivity> c = open().visible()) {
            picture(c.get(), prefix + "00-first", w, h);
        }
    }

    /** Every scene at a chosen moment, on its own ground. */
    @Test @Config(sdk = 36, qualifiers = "xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesOfEveryScene() throws Exception {
        int w = 480, h = 330, cols = 6;
        Scene[] all = Scene.values();
        android.graphics.Bitmap b = android.graphics.Bitmap.createBitmap(w * cols,
                h * ((all.length + cols - 1) / cols), android.graphics.Bitmap.Config.ARGB_8888);
        android.graphics.Canvas canvas = new android.graphics.Canvas(b);
        android.graphics.Paint label = new android.graphics.Paint();
        label.setTextSize(22);
        for (int i = 0; i < all.length; i++) {
            StageView v = new StageView(RuntimeEnvironment.getApplication());
            v.layout(0, 0, w, h);
            v.slip("example.com");
            v.show(all[i]);
            v.progress(7, 18);
            v.freezeAt(all[i].holding() ? 900 : 60_000);
            canvas.save();
            canvas.translate(i % cols * w, i / cols * h);
            canvas.clipRect(0, 0, w, h);
            canvas.drawColor(all[i].ground);
            v.draw(canvas);
            canvas.drawText(all[i].name(), 10, 26, label);
            canvas.restore();
        }
        new java.io.File("build/reports/visual").mkdirs();
        try (java.io.FileOutputStream out = new java.io.FileOutputStream("build/reports/visual/scenes.png")) {
            b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out);
        }
    }

    /** The app's own drawings, large and without a ground, for pages and store artwork. */
    @Test @Config(sdk = 36, qualifiers = "xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesOfTheArt() throws Exception {
        java.io.File dir = new java.io.File("build/reports/visual/art");
        dir.mkdirs();
        for (Scene s : new Scene[]{Scene.READY_WRITE, Scene.PROVING, Scene.WRITTEN, Scene.PARTIAL, Scene.UNFAMILIAR}) {
            StageView v = new StageView(RuntimeEnvironment.getApplication());
            v.layout(0, 0, 1440, 1000);
            v.slip("example.com");
            v.show(s);
            v.progress(12, 18);
            v.freezeAt(s.holding() ? 900 : 60_000);
            android.graphics.Bitmap b = android.graphics.Bitmap.createBitmap(1440, 1000,
                    android.graphics.Bitmap.Config.ARGB_8888);
            v.draw(new android.graphics.Canvas(b));
            try (java.io.FileOutputStream out = new java.io.FileOutputStream(
                    new java.io.File(dir, s.name().toLowerCase(java.util.Locale.ROOT) + ".png"))) {
                b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out);
            }
        }
    }

    @Test @Config(sdk = 36, qualifiers = "zh-rTW-w360dp-h780dp-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesChinese() throws Exception { gallery("zh-", 720, 1560); }

    @Test @Config(sdk = 36, qualifiers = "w360dp-h780dp-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesPortrait() throws Exception { gallery("p-", 720, 1560); }

    @Test @Config(sdk = 36, qualifiers = "ja-w360dp-h780dp-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesJapanese() throws Exception { gallery("ja-", 720, 1560); }

    @Test @Config(sdk = 36, qualifiers = "zh-rTW-w320dp-h640dp-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesLargeText() throws Exception {
        RuntimeEnvironment.setFontScale(2f);
        try { gallery("zh200-", 640, 1280); } finally { RuntimeEnvironment.setFontScale(1f); }
    }

    @Test @Config(sdk = 36, qualifiers = "w780dp-h360dp-land-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesLandscape() throws Exception { gallery("l-", 1560, 720); }
}
