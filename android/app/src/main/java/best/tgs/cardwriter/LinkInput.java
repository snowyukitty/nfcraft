package best.tgs.cardwriter;

import java.io.UnsupportedEncodingException;
import java.net.IDN;
import java.util.Locale;

/**
 * Turns what people actually type or paste into the exact link a card can
 * hold, without ever changing where it leads. Anything it cannot tidy safely
 * comes back unchanged for {@link Ndef#problem} to explain.
 */
final class LinkInput {
    private LinkInput() { }

    static String tidy(String text) {
        String value = text == null ? "" : text.trim();
        if (value.isEmpty() || value.length() > 2048) return value;
        for (int i = 0; i < value.length(); i++) {
            if (Character.isWhitespace(value.charAt(i)) || Character.isISOControl(value.charAt(i))) return value;
        }
        String lower = value.toLowerCase(Locale.ROOT);
        if (lower.startsWith("https://")) {
            value = "https://" + value.substring(8);
        } else if (!lower.contains(":") && value.indexOf('@') < 0 && looksLikeHost(value)) {
            value = "https://" + value;
        } else {
            return value;
        }
        int end = 8;
        while (end < value.length() && "/?#".indexOf(value.charAt(end)) < 0) end++;
        String host = value.substring(8, end);
        String rest = value.substring(end);
        if (!ascii(host)) {
            try {
                host = IDN.toASCII(host);
            } catch (IllegalArgumentException e) {
                return value;
            }
        }
        return "https://" + host + escape(rest);
    }

    private static boolean looksLikeHost(String value) {
        int end = 0;
        while (end < value.length() && "/?#".indexOf(value.charAt(end)) < 0) end++;
        String host = value.substring(0, end);
        int dot = host.lastIndexOf('.');
        return dot > 0 && dot < host.length() - 1 && !Character.isDigit(host.charAt(host.length() - 1));
    }

    private static boolean ascii(String value) {
        for (int i = 0; i < value.length(); i++) if (value.charAt(i) > 126) return false;
        return true;
    }

    /** Percent-encodes only non-ASCII characters; existing escapes stay as they are. */
    private static String escape(String value) {
        if (ascii(value)) return value;
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < value.length(); ) {
            int point = value.codePointAt(i);
            int size = Character.charCount(point);
            if (point < 127) {
                out.append((char) point);
            } else {
                try {
                    for (byte b : value.substring(i, i + size).getBytes("UTF-8")) {
                        out.append(String.format(Locale.ROOT, "%%%02X", b & 0xFF));
                    }
                } catch (UnsupportedEncodingException e) {
                    return value;
                }
            }
            i += size;
        }
        return out.toString();
    }

    /** The part people recognise. */
    static String host(String link) {
        if (link == null || !link.startsWith("https://")) return "";
        int end = 8;
        while (end < link.length() && "/?#".indexOf(link.charAt(end)) < 0) end++;
        return link.substring(8, end);
    }
}
