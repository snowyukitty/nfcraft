package app.nfcraft;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.util.AttributeSet;
import android.view.View;

import java.util.Collections;
import java.util.List;

/** One lantern for each distinct card proven in this session; ten become one large one. */
public final class LanternString extends View {
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path cord = new Path();
    private List<LinkFace> faces = Collections.emptyList();

    public LanternString(Context context, AttributeSet attributes) {
        super(context, attributes);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    /** The face of each finished card, oldest first. */
    void setFaces(List<LinkFace> faces) {
        this.faces = faces;
        invalidate();
    }

    @Override protected void onDraw(Canvas c) {
        float u = getResources().getDisplayMetrics().density;
        int count = faces.size();
        int tens = Math.min(count / 10, 5), ones = count % 10;
        float width = getWidth();
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(2 * u);
        paint.setColor(Look.FOREST);
        cord.reset();
        cord.moveTo(0, 5 * u);
        cord.quadTo(width / 2, 15 * u, width, 5 * u);
        c.drawPath(cord, paint);
        paint.setStyle(Paint.Style.FILL);
        int slots = tens + ones;
        float step = slots == 0 ? 0 : Math.min(33 * u, (width - 33 * u) / slots);
        float x = (width - step * (slots - 1)) / 2;
        for (int i = 0; i < slots; i++, x += step) {
            float at = x / width, y = 5 * u + 20 * u * at * (1 - at);
            // Ten together are only a count; each single one is a card with its own face.
            boolean ten = i < tens;
            LinkFace face = ten ? LinkFace.BRAND : faces.get(count - ones + i - tens);
            float wide = (ten ? 32 : 26) * u;
            new FaceArt(face).draw(c, paint, x, y + wide * 0.42f, wide, true);
        }
    }
}
