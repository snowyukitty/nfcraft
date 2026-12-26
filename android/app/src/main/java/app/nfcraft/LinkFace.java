package app.nfcraft;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Locale;

/**
 * The lantern face a link always has: same link, same face, on every phone.
 *
 * It helps a person tell cards apart. It proves nothing: different links can
 * share a face, and only a full readback lights a lantern. The numbers here are
 * printed on people's labels, so the mapping must never change; a new look
 * needs a new version beside this one.
 */
final class LinkFace {
    static final int EYES = 6, MOUTHS = 5, CROWNS = 4;
    static final int COUNT = EYES * MOUTHS * CROWNS;
    /** The app's own face, for when there is no link. No link is ever given it. */
    static final LinkFace BRAND = new LinkFace(0);

    final int number;
    final int eyes;
    final int mouth;
    final int crown;

    LinkFace(int number) {
        this.number = number;
        eyes = number % EYES;
        mouth = number / EYES % MOUTHS;
        crown = number / EYES / MOUTHS;
    }

    static LinkFace of(String link) {
        String same = same(link);
        if (same == null) return BRAND;
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(("nfcraft-face-1\n" + same).getBytes(StandardCharsets.UTF_8));
            long n = (hash[0] & 0xFFL) << 24 | (hash[1] & 0xFFL) << 16 | (hash[2] & 0xFFL) << 8 | hash[3] & 0xFFL;
            return new LinkFace((int) (1 + n % (COUNT - 1)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e); // Every Android version has SHA-256.
        }
    }

    /**
     * Spellings that are the same address by definition: host in any case, the
     * default port, and an empty path. Everything else, tracking included, is
     * part of what the card holds and changes the face.
     */
    private static String same(String link) {
        String host = LinkInput.host(link);
        if (host.isEmpty()) return null;
        String rest = link.substring(8 + host.length());
        host = host.toLowerCase(Locale.ROOT);
        if (host.endsWith(":443")) host = host.substring(0, host.length() - 4);
        return "https://" + host + (rest.startsWith("/") ? rest : "/" + rest);
    }

    @Override public boolean equals(Object other) {
        return other instanceof LinkFace && ((LinkFace) other).number == number;
    }

    @Override public int hashCode() {
        return number;
    }
}
