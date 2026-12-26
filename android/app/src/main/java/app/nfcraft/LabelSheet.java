package app.nfcraft;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.pdf.PdfDocument;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintDocumentInfo;
import android.print.pdf.PrintedPdfDocument;

import java.io.IOException;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;

/**
 * A sheet of labels to cut out and stick on finished cards.
 *
 * A label says which link a card is for. It carries no check mark, no card ID
 * and no light, because paper cannot know what a card holds.
 */
final class LabelSheet extends PrintDocumentAdapter {
    private static final float MM = 72 / 25.4f;
    /** Fits on a bank-card-sized card, three across on both A4 and US Letter. */
    static final float WIDTH = 62 * MM, HEIGHT = 34 * MM;
    private static final float MARGIN = 5 * MM;

    private final Context context;
    private final List<String> links;
    private PrintAttributes attributes;

    LabelSheet(Context context, List<String> links) {
        this.context = context;
        this.links = new ArrayList<>(links);
    }

    static int columns(float width) { return (int) ((width - 2 * MARGIN) / WIDTH); }

    static int rows(float height) { return (int) ((height - 2 * MARGIN) / HEIGHT); }

    /**
     * What each place on the sheet gets. One page is filled with copies, shared
     * out evenly and kept together, since several cards often hold one link.
     */
    static List<String> places(List<String> links, int perPage) {
        List<String> all = new ArrayList<>();
        if (perPage < 1 || links.isEmpty()) return all;
        int each = Math.max(1, perPage / links.size());
        int extra = links.size() < perPage ? perPage % links.size() : 0;
        for (int i = 0; i < links.size(); i++) {
            for (int n = each + (i < extra ? 1 : 0); n > 0; n--) all.add(links.get(i));
        }
        return all;
    }

    private static int pages(int places, int perPage) {
        return (places + perPage - 1) / perPage;
    }

    /** The printable part of the page, measured exactly as the document itself will be. */
    private static Rect printable(PrintedPdfDocument document) {
        return document.getPageContentRect();
    }

    private static int perPage(Rect area) {
        return Math.max(0, columns(area.width())) * Math.max(0, rows(area.height()));
    }

    static int perPage(Context context, PrintAttributes attributes) {
        if (attributes.getMediaSize() == null) return 0;
        PrintedPdfDocument measure = new PrintedPdfDocument(context, attributes);
        try {
            return perPage(printable(measure));
        } finally {
            measure.close();
        }
    }

    @Override public void onLayout(PrintAttributes old, PrintAttributes next, CancellationSignal cancel,
            LayoutResultCallback callback, Bundle extras) {
        if (cancel.isCanceled()) {
            callback.onLayoutCancelled();
            return;
        }
        attributes = next.getMinMargins() != null || next.getMediaSize() == null ? next
                : new PrintAttributes.Builder().setMediaSize(next.getMediaSize())
                        .setMinMargins(PrintAttributes.Margins.NO_MARGINS).build();
        int perPage = perPage(context, attributes);
        if (perPage < 1) {
            callback.onLayoutFailed(context.getString(R.string.labels_paper));
            return;
        }
        callback.onLayoutFinished(new PrintDocumentInfo.Builder("nfcraft-labels.pdf")
                .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                .setPageCount(pages(places(links, perPage).size(), perPage)).build(), !next.equals(old));
    }

    @Override public void onWrite(PageRange[] wanted, ParcelFileDescriptor out, CancellationSignal cancel,
            WriteResultCallback callback) {
        PageRange[] written = null;
        PrintedPdfDocument document = new PrintedPdfDocument(context, attributes);
        // The callback comes last, after the file and the document are closed.
        try (OutputStream file = new ParcelFileDescriptor.AutoCloseOutputStream(out)) {
            written = write(document, wanted, cancel, file);
        } catch (IOException e) {
            written = null;
        } finally {
            document.close();
        }
        if (cancel.isCanceled()) callback.onWriteCancelled();
        else if (written == null) callback.onWriteFailed(null);
        else callback.onWriteFinished(written);
    }

    /** The pages written, or null when there was nothing to write or the job was cancelled. */
    private PageRange[] write(PrintedPdfDocument document, PageRange[] wanted, CancellationSignal cancel,
            OutputStream file) throws IOException {
        Rect area = printable(document);
        int perPage = perPage(area);
        if (perPage < 1) return null;
        int pages = pages(places(links, perPage).size(), perPage);
        List<PageRange> written = new ArrayList<>();
        for (int i = 0; i < pages; i++) {
            if (!wanted(wanted, i)) continue;
            if (cancel.isCanceled()) return null;
            PdfDocument.Page page = document.startPage(i);
            // This canvas already starts at the corner of the printable part.
            draw(context, page.getCanvas(), area.width(), area.height(), links, i);
            document.finishPage(page);
            written.add(new PageRange(i, i));
        }
        if (written.isEmpty() || cancel.isCanceled()) return null;
        document.writeTo(file);
        return written.toArray(new PageRange[0]);
    }

    private static boolean wanted(PageRange[] ranges, int page) {
        for (PageRange range : ranges) if (page >= range.getStart() && page <= range.getEnd()) return true;
        return false;
    }

    /** Draws one page in points, so a label has its real size on any paper. */
    static void draw(Context context, Canvas c, float width, float height, List<String> links, int page) {
        int columns = columns(width), rows = rows(height), perPage = columns * rows;
        List<String> places = places(links, perPage);
        float left = (width - columns * WIDTH) / 2, top = (height - rows * HEIGHT) / 2;
        Paint cut = new Paint(Paint.ANTI_ALIAS_FLAG);
        cut.setStyle(Paint.Style.STROKE);
        cut.setStrokeWidth(0.5f);
        cut.setColor(0xFFB0A79C);
        cut.setPathEffect(new DashPathEffect(new float[]{3, 3}, 0));
        for (int i = page * perPage, n = 0; i < places.size() && n < perPage; i++, n++) {
            float x = left + n % columns * WIDTH, y = top + n / columns * HEIGHT;
            label(context, c, x, y, places.get(i));
            // Neighbours share a line, so one cut separates two labels.
            c.drawLine(x, y, x + WIDTH, y, cut);
            c.drawLine(x, y, x, y + HEIGHT, cut);
            c.drawLine(x + WIDTH, y, x + WIDTH, y + HEIGHT, cut);
            c.drawLine(x, y + HEIGHT, x + WIDTH, y + HEIGHT, cut);
        }
    }

    private static void label(Context context, Canvas c, float x, float y, String link) {
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        float face = 23 * MM, pad = 3.5f * MM;
        LinkFace own = LinkFace.of(link);
        int crown = own.crown;
        new FaceArt(own).draw(c, paint, x + pad + face / 2, y + HEIGHT / 2 + (crown > 1 ? 1 : 0) * MM, face, false);
        float at = x + pad + face + 3 * MM, room = x + WIDTH - pad - at;
        String[] path = lines(pathOf(link));
        paint.setColor(Look.INK);
        paint.setTypeface(Look.bold(context));
        float size = 12;
        String host = LinkInput.host(link);
        paint.setTextSize(size);
        size = Math.max(7, Math.min(size, size * room / paint.measureText(host)));
        paint.setTextSize(size);
        float middle = y + HEIGHT / 2 + (path.length == 0 ? size * 0.35f : path.length == 1 ? -1 : -5);
        c.drawText(fit(paint, host, room), at, middle, paint);
        paint.setTypeface(Look.mono(context));
        paint.setTextSize(7);
        paint.setColor(Look.SOFT);
        for (int i = 0; i < path.length; i++) {
            c.drawText(fit(paint, path[i], room), at, middle + 11 + i * 9, paint);
        }
    }

    /** What tells two links on one site apart. A query can hold anything, so only its presence shows. */
    static String pathOf(String link) {
        String rest = link.substring(8 + LinkInput.host(link).length());
        int query = rest.indexOf('?');
        String path = query < 0 ? rest : rest.substring(0, query);
        if (path.equals("/")) path = "";
        return query < 0 ? path : path + "?\u2026";
    }

    /** One or two lines of about eighteen characters; a longer path keeps both its ends. */
    private static String[] lines(String path) {
        if (path.isEmpty()) return new String[0];
        if (path.length() <= 18) return new String[]{path};
        if (path.length() > 36) path = path.substring(0, 17) + "\u2026" + path.substring(path.length() - 18);
        return new String[]{path.substring(0, 18), path.substring(18)};
    }

    private static String fit(Paint paint, String text, float room) {
        if (paint.measureText(text) <= room) return text;
        int keep = text.length();
        while (keep > 2 && paint.measureText(cut(text, keep)) > room) keep--;
        return cut(text, keep);
    }

    private static String cut(String text, int keep) {
        return text.substring(0, keep / 2) + "\u2026" + text.substring(text.length() - (keep - keep / 2));
    }
}
