package app.nfcraft;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.os.Looper;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintJob;
import android.print.PrintManager;
import android.widget.ListView;

import java.io.File;
import java.io.FileOutputStream;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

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

/** Faces are printed on people's labels, so the mapping is checked against fixed numbers. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = {28, 36})
public class LinkFaceTest {
    private static final List<String> LINKS = Arrays.asList(
            "https://example.com/portfolio", "https://example.com/menu", "https://example.org",
            "https://garden.example.net/plants/tomato-seedlings/watering-guide?from=card",
            "https://a-rather-long-name.workshop.example.com/", "https://example.com/wifi");

    private static int face(String link) { return LinkFace.of(link).number; }

    @Test public void theMappingNeverChanges() {
        assertEquals(45, face("https://example.com/portfolio"));
        assertEquals(53, face("https://example.com/"));
        assertEquals(106, face("https://example.org/a?b=c"));
    }

    @Test public void sameAddressSameFaceAndEverythingElseCounts() {
        int home = face("https://example.com");
        assertEquals(home, face("https://EXAMPLE.com/"));
        assertEquals(home, face("https://example.com:443"));
        assertEquals(face("https://example.com/?a=1"), face("https://example.com?a=1"));
        Set<Integer> different = new HashSet<>();
        for (String link : new String[]{"https://example.com/a", "https://example.com/A",
                "https://example.com/a?utm_source=x"}) different.add(face(link));
        assertEquals(3, different.size());
    }

    @Test public void noLinkHasTheBrandFaceAndNoLinkIsGivenIt() {
        for (String none : new String[]{null, "", "http://example.com", "text"}) {
            assertSame(LinkFace.BRAND, LinkFace.of(none));
        }
        Set<Integer> seen = new HashSet<>();
        for (int i = 0; i < 5000; i++) seen.add(face("https://example.com/" + i));
        assertFalse(seen.contains(0));
        assertEquals(LinkFace.COUNT - 1, seen.size());
    }

    @Test public void aSheetIsFilledFairlyAndNeverDropsALink() {
        assertEquals(3, LabelSheet.columns(595)); assertEquals(8, LabelSheet.rows(842));
        assertEquals(3, LabelSheet.columns(612)); assertEquals(7, LabelSheet.rows(792));
        for (int n = 1; n <= 10; n++) for (int cells : new int[]{1, 2, 3, 7, 21, 24}) {
            List<String> links = new java.util.ArrayList<>();
            for (int i = 0; i < n; i++) links.add("https://example.com/" + i);
            List<String> places = LabelSheet.places(links, cells);
            assertEquals(new HashSet<>(links), new HashSet<>(places));
            assertEquals(Math.max(n, cells), places.size());
            int most = 0, least = 99;
            for (String link : links) {
                int copies = Collections.frequency(places, link);
                most = Math.max(most, copies); least = Math.min(least, copies);
            }
            assertTrue(most - least <= 1);
        }
        assertTrue(LabelSheet.places(LINKS, 0).isEmpty());
    }

    @Test public void aLabelShowsThePathButNeverTheQuery() {
        assertEquals("/a?\u2026", LabelSheet.pathOf("https://example.com/a?token=secret"));
        assertEquals("?\u2026", LabelSheet.pathOf("https://example.com/?token=secret"));
        assertEquals("", LabelSheet.pathOf("https://example.com/"));
        assertEquals("", LabelSheet.pathOf("https://example.com"));
    }

    @Test public void labelsAreChosenFromRecentLinksAndAtLeastOne() {
        RuntimeEnvironment.getApplication().getSharedPreferences("card-writer", Context.MODE_PRIVATE).edit().clear()
                .putString("recent_urls_v1", new org.json.JSONArray(LINKS.subList(0, 2)).toString()).commit();
        try (ActivityController<MainActivity> c = Robolectric.buildActivity(MainActivity.class).setup()) {
            c.get().showLabels();
            shadowOf(Looper.getMainLooper()).idle();
            AlertDialog dialog = ShadowAlertDialog.getLatestAlertDialog();
            ListView list = dialog.getListView();
            assertEquals(2, list.getCheckedItemCount());
            for (int i = 0; i < 2; i++) list.performItemClick(null, i, i);
            assertEquals(0, list.getCheckedItemCount());
            assertFalse(dialog.getButton(AlertDialog.BUTTON_POSITIVE).isEnabled());
            list.performItemClick(null, 1, 1);
            assertTrue(dialog.getButton(AlertDialog.BUTTON_POSITIVE).isEnabled());
            assertTrue("choosing does not close the list", dialog.isShowing());
        }
    }

    /** The print screen has been asked for, but this one has not been covered yet. */
    @Implements(PrintManager.class)
    public static class Printer {
        static boolean works;
        @Implementation protected PrintJob print(String name, PrintDocumentAdapter sheet, PrintAttributes asked) {
            return works ? Shadow.newInstanceOf(PrintJob.class) : null;
        }
    }

    @Test @Config(shadows = Printer.class)
    public void noCardIsAdmittedBetweenTheListAndThePrintScreen() {
        byte[] card = new SimCard(TagProfile.NTAG215, 9).uid();
        for (boolean works : new boolean[]{true, false}) {
            Printer.works = works;
            RuntimeEnvironment.getApplication().getSharedPreferences("card-writer", Context.MODE_PRIVATE).edit()
                    .clear().putString("url", LINKS.get(0))
                    .putString("recent_urls_v1", new org.json.JSONArray(LINKS).toString()).commit();
            try (ActivityController<MainActivity> c = Robolectric.buildActivity(MainActivity.class).setup()) {
                c.get().showLabels();
                shadowOf(Looper.getMainLooper()).idle();
                AlertDialog list = ShadowAlertDialog.getLatestAlertDialog();
                list.getButton(AlertDialog.BUTTON_POSITIVE).performClick();
                shadowOf(Looper.getMainLooper()).idle();
                assertEquals(works, !list.isShowing());
                if (works) {
                    assertNull("nothing is written while the print screen opens", c.get().admit(card));
                    c.pause();
                    assertNull(c.get().admit(card));
                    c.resume();
                } else {
                    assertEquals(c.get().getString(R.string.labels_unavailable),
                            org.robolectric.shadows.ShadowToast.getTextOfLatestToast());
                    assertNull("a failed print is not a wish to write", c.get().admit(card));
                    list.cancel();
                    shadowOf(Looper.getMainLooper()).idle();
                }
                assertNotNull("scanning comes back", c.get().admit(card));
                c.get().release();
            }
        }
    }

    @Test @Config(sdk = 36)
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void labelsStayInsideWhatThePrinterCanReach() {
        assertEquals(24, cells(PrintAttributes.MediaSize.ISO_A4, 0));
        assertEquals(21, cells(PrintAttributes.MediaSize.NA_LETTER, 0));
        assertEquals("half an inch of margin leaves two columns", 2 * 7,
                cells(PrintAttributes.MediaSize.ISO_A4, 500));
        assertEquals(0, cells(new PrintAttributes.MediaSize("tiny", "tiny", 2000, 3000), 0));
    }

    private static int cells(PrintAttributes.MediaSize paper, int margin) {
        return LabelSheet.perPage(RuntimeEnvironment.getApplication(), new PrintAttributes.Builder()
                .setMediaSize(paper).setMinMargins(new PrintAttributes.Margins(margin, margin, margin, margin)).build());
    }

    @Test @Config(sdk = 36, qualifiers = "xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesOfFacesAndLabels() throws Exception {
        Context context = RuntimeEnvironment.getApplication();
        int cols = 15, cell = 130;
        Bitmap all = Bitmap.createBitmap(cols * cell, LinkFace.COUNT / cols * cell, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(all);
        canvas.drawColor(Look.CREAM);
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        for (int i = 0; i < LinkFace.COUNT; i++) {
            float x = (i % cols + 0.42f) * cell, y = (i / cols + 0.55f) * cell;
            FaceArt art = new FaceArt(new LinkFace(i));
            art.draw(canvas, paint, x, y, 84, false);
            art.draw(canvas, paint, x + 58, y + 40, 24, false);
        }
        save(all, "faces");
        Bitmap lit = Bitmap.createBitmap(4 * 480, 660, Bitmap.Config.ARGB_8888);
        Canvas four = new Canvas(lit);
        for (int crown = 0; crown < 8; crown++) {
            StageView v = new StageView(context);
            v.layout(0, 0, 480, 330);
            v.slip("snowy.example.com");
            v.face(new LinkFace(crown % 4 * LinkFace.EYES * LinkFace.MOUTHS + crown * 3 + 1));
            v.show(crown < 4 ? Scene.WRITTEN : Scene.READ_LINK);
            v.freezeAt(60_000);
            four.save();
            four.translate(crown % 4 * 480, crown / 4 * 330);
            four.clipRect(0, 0, 480, 330);
            four.drawColor(crown < 4 ? Look.LEAF : Look.LILAC);
            v.draw(four);
            four.restore();
        }
        save(lit, "crowns");
        float wide = 3 * LabelSheet.WIDTH + 30, high = 2 * LabelSheet.HEIGHT + 30;
        Bitmap six = Bitmap.createBitmap((int) wide * 2, (int) high * 2, Bitmap.Config.ARGB_8888);
        Canvas sample = new Canvas(six);
        sample.drawColor(Color.WHITE);
        sample.scale(2, 2);
        LabelSheet.draw(context, sample, wide, high, LINKS, 0);
        save(six, "labels");
        for (float[] size : new float[][]{{595, 842}, {612, 792}}) {
            Bitmap sheet = Bitmap.createBitmap((int) size[0] * 2, (int) size[1] * 2, Bitmap.Config.ARGB_8888);
            Canvas page = new Canvas(sheet);
            page.drawColor(Color.WHITE);
            page.scale(2, 2);
            LabelSheet.draw(context, page, size[0], size[1], LINKS, 0);
            save(sheet, size[0] == 595 ? "labels-a4" : "labels-letter");
        }
    }

    @Test @Config(sdk = 36, qualifiers = "w360dp-h780dp-xhdpi")
    @GraphicsMode(GraphicsMode.Mode.NATIVE)
    public void picturesOfTheLists() throws Exception {
        RuntimeEnvironment.getApplication().getSharedPreferences("card-writer", Context.MODE_PRIVATE).edit().clear()
                .putString("recent_urls_v1", new org.json.JSONArray(LINKS).toString()).commit();
        try (ActivityController<MainActivity> c = Robolectric.buildActivity(MainActivity.class).setup()) {
            for (String name : new String[]{"list-recent", "list-labels"}) {
                if (name.endsWith("recent")) c.get().findViewById(R.id.recentUrls).performClick();
                else c.get().showLabels();
                shadowOf(Looper.getMainLooper()).idle();
                AlertDialog dialog = ShadowAlertDialog.getLatestAlertDialog();
                android.view.View all = dialog.getWindow().getDecorView();
                all.measure(android.view.View.MeasureSpec.makeMeasureSpec(660, android.view.View.MeasureSpec.EXACTLY),
                        android.view.View.MeasureSpec.makeMeasureSpec(1300, android.view.View.MeasureSpec.AT_MOST));
                all.layout(0, 0, all.getMeasuredWidth(), all.getMeasuredHeight());
                Bitmap picture = Bitmap.createBitmap(all.getWidth(), all.getHeight(), Bitmap.Config.ARGB_8888);
                all.draw(new Canvas(picture));
                save(picture, name);
                dialog.dismiss();
                shadowOf(Looper.getMainLooper()).idle();
            }
        }
    }

    private static void save(Bitmap picture, String name) throws Exception {
        File dir = new File("build/reports/visual/flow");
        dir.mkdirs();
        try (FileOutputStream out = new FileOutputStream(new File(dir, name + ".png"))) {
            picture.compress(Bitmap.CompressFormat.PNG, 100, out);
        }
    }
}
