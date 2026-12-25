package best.tgs.cardwriter;

import org.junit.Test;
import static org.junit.Assert.*;

/** The screen's promises that need no phone to check. */
public class LookTest {
    @Test public void everyTextPairMeetsWcagAa() {
        for (Scene scene : Scene.values()) {
            assertTrue(scene + " text", Look.contrast(Look.INK, scene.ground) >= 4.5);
            // The wordmark and top icons are large; everything smaller is ink.
            assertTrue(scene + " wordmark", Look.contrast(Look.FOREST, scene.ground) >= 3);
        }
        int[][] pairs = {{Look.CREAM, Look.FOREST}, {Look.INK, Look.CREAM}, {Look.INK, Look.TRACK},
                {Look.SOFT, Look.PAPER}, {Look.SOFT, Look.CREAM}, {Look.ERROR, Look.PAPER},
                {Look.FOREST, Look.PAPER}, {Look.FOREST, Look.CREAM}, {Look.INK, Look.PAPER}};
        for (int[] pair : pairs) assertTrue(Look.contrast(pair[0], pair[1]) >= 4.5);
    }

    @Test public void theLanternIsLitOnlyForProof() {
        for (Scene scene : Scene.values()) {
            boolean proven = scene == Scene.WRITTEN || scene == Scene.FINISHED || scene == Scene.ALREADY;
            assertEquals(scene.name(), proven, scene.lit());
            assertEquals(scene.name(), proven, scene.ground == Look.LEAF);
        }
    }

    @Test public void typedLinksAreTidiedWithoutChangingWhereTheyLead() {
        String[][] same = {
                {" https://example.com/a ", "https://example.com/a"},
                {"HTTPS://example.com/A", "https://example.com/A"},
                {"example.com", "https://example.com"},
                {"example.com/path?q=1", "https://example.com/path?q=1"},
                {"https://m\u00fcnchen.example/", "https://xn--mnchen-3ya.example/"},
                {"https://example.com/\u5361\u7247", "https://example.com/%E5%8D%A1%E7%89%87"},
                {"https://example.com/%E5%8D%A1?x=%20", "https://example.com/%E5%8D%A1?x=%20"}};
        for (String[] pair : same) {
            assertEquals(pair[1], LinkInput.tidy(pair[0]));
            assertNull(pair[0], Ndef.problem(LinkInput.tidy(pair[0])));
        }
        // Never upgraded, guessed or trimmed into something else.
        String[] refused = {"http://example.com", "javascript:alert(1)", "me@example.com", "https://a@example.com",
                "https://example.com/#x", "example", "192.168.0.1", "two words.com", "https://a.example https://b.example",
                "mailto:me@example.com", "", null};
        for (String value : refused) assertNotNull(String.valueOf(value), Ndef.problem(LinkInput.tidy(value)));
    }

    @Test public void hostIsReadFromAValidLink() {
        assertEquals("example.com:8443", LinkInput.host("https://example.com:8443/a"));
        assertEquals("example.com", LinkInput.host("https://example.com?x"));
        assertEquals("", LinkInput.host("nope"));
    }
}
