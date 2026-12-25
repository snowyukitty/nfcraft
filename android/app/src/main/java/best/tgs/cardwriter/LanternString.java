package best.tgs.cardwriter;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.util.AttributeSet;
import android.view.View;

/** One lantern for each distinct card proven in this session; ten become one large one. */
public final class LanternString extends View {
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path cord = new Path();
    private final RectF box = new RectF();
    private int count;

    public LanternString(Context context, AttributeSet attributes) {
        super(context, attributes);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    void setCount(int count) {
        this.count = count;
        invalidate();
    }

    @Override protected void onDraw(Canvas c) {
        float u = getResources().getDisplayMetrics().density;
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
        float step = slots == 0 ? 0 : Math.min(26 * u, (width - 28 * u) / slots);
        float x = (width - step * (slots - 1)) / 2;
        for (int i = 0; i < slots; i++, x += step) {
            float at = x / width, y = 5 * u + 20 * u * at * (1 - at);
            float r = (i < tens ? 11 : 7.5f) * u;
            paint.setColor(Look.PUMPKIN);
            box.set(x - r, y + 1 * u, x + r, y + 1 * u + r * 1.55f);
            c.drawRoundRect(box, 4 * u, 4 * u, paint);
            paint.setColor(Look.LIGHT);
            float e = r * 0.3f, top = y + 1 * u + r * 0.45f;
            c.drawRect(x - r * 0.62f, top, x - r * 0.62f + e * 1.6f, top + e, paint);
            c.drawRect(x + r * 0.62f - e * 1.6f, top, x + r * 0.62f, top + e, paint);
            box.set(x - r * 0.5f, top + e * 1.1f, x + r * 0.5f, top + e * 2.6f);
            c.drawArc(box, 0, 180, true, paint);
        }
    }
}
