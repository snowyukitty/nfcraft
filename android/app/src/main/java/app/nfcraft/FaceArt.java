package app.nfcraft;

import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.drawable.Drawable;

/**
 * One face cut out of paper, around (0, 0), 114 by 72 units. The first of each
 * kind is the app icon's own. Every shape is friendly on purpose: no frown, no
 * slanted brow, nothing that could be read as an error.
 */
final class FaceArt {
    /** Half the width, and the room above the middle that the tallest crown needs. */
    static final float HALF = 57, TOP = 50, BOTTOM = 36;

    final LinkFace face;
    final Path sleeve = new Path();
    /** The same outline, starting at the middle of the crown, for the progress ring. */
    final Path rim = new Path();
    final Path eyes = new Path();
    final Path mouth = new Path();

    FaceArt(LinkFace face) {
        this.face = face;
        rim.moveTo(0, middle(face.crown));
        half(rim, face.crown, 1);
        rim.lineTo(57, 17); rim.quadTo(57, 36, 38, 36);
        rim.lineTo(-38, 36); rim.quadTo(-57, 36, -57, 17);
        half(rim, face.crown, -1);
        rim.close();
        sleeve.set(rim);
        eye(-1);
        eye(1);
        mouth();
    }

    /** How much higher a slip of paper must rise for its text to clear this crown. */
    float lift() {
        return face.crown == 2 ? 13 : face.crown == 3 ? 15 : 0;
    }

    float middle() {
        return middle(face.crown);
    }

    private static float middle(int crown) {
        return crown == 1 ? -19 : crown == 2 ? -48 : -36;
    }

    /** The top edge: outwards from the middle on the right, back to it on the left. */
    private static void half(Path p, int crown, int side) {
        float[] points;
        switch (crown) {
            case 1: points = new float[]{23, -36, 57, -36}; break;                       // one deep notch
            case 2: points = new float[]{9, -48, 9, -36, 57, -36}; break;                // a stalk
            case 3: points = new float[]{20, -36, 38, -50, 57, -36}; break;              // two ears
            default: points = new float[]{17, -25, 28.5f, -36, 57, -36};                 // two notches
        }
        if (side > 0) for (int i = 0; i < points.length; i += 2) p.lineTo(points[i], points[i + 1]);
        else for (int i = points.length - 2; i >= 0; i -= 2) p.lineTo(-points[i], points[i + 1]);
    }

    private void eye(int s) {
        Path p = eyes;
        switch (face.eyes) {
            case 1: // round
                p.addCircle(s * 23, -3, 12, Path.Direction.CW);
                break;
            case 2: // tall
                p.addRoundRect(s * 21 - 6.5f, -17, s * 21 + 6.5f, 10, 6.5f, 6.5f, Path.Direction.CW);
                break;
            case 3: // smiling
                p.moveTo(s * 9, 6);
                p.cubicTo(s * 9, -20, s * 39, -20, s * 39, 6);
                p.lineTo(s * 31, 6);
                p.cubicTo(s * 31, -8, s * 17, -8, s * 17, 6);
                p.close();
                break;
            case 4: // tent
                p.moveTo(s * 24, -18);
                p.lineTo(s * 40, 8);
                p.lineTo(s * 8, 8);
                p.close();
                break;
            case 5: // star
                p.moveTo(s * 23, -20);
                p.quadTo(s * 25, -6, s * 39, -4);
                p.quadTo(s * 25, -2, s * 23, 12);
                p.quadTo(s * 21, -2, s * 7, -4);
                p.quadTo(s * 21, -6, s * 23, -20);
                p.close();
                break;
            default:
                p.moveTo(s * 40, -14);
                p.lineTo(s * 6, -14);
                p.lineTo(s * 11.5f, 8);
                p.lineTo(s * 40, 8);
                p.close();
        }
    }

    private void mouth() {
        Path p = mouth;
        switch (face.mouth) {
            case 1: // singing
                p.addOval(-8, 13, 8, 30, Path.Direction.CW);
                break;
            case 2: // crescent
                p.moveTo(-32, 13);
                p.quadTo(0, 45, 32, 13);
                p.quadTo(0, 28, -32, 13);
                p.close();
                break;
            case 3: // one tooth
                p.moveTo(-28.5f, 14);
                p.lineTo(-7, 14); p.lineTo(-7, 22); p.lineTo(7, 22); p.lineTo(7, 14);
                p.lineTo(28.5f, 14);
                p.quadTo(24, 30, 0, 30);
                p.quadTo(-24, 30, -28.5f, 14);
                p.close();
                break;
            case 4: // cat
                p.moveTo(-23, 15);
                p.lineTo(23, 15);
                p.cubicTo(23, 32, 1, 32, 0, 20);
                p.cubicTo(-1, 32, -23, 32, -23, 15);
                p.close();
                break;
            default:
                p.moveTo(-28.5f, 16);
                p.lineTo(28.5f, 16);
                p.quadTo(23, 28, 0, 28);
                p.quadTo(-23, 28, -28.5f, 16);
                p.close();
        }
    }

    /** Small and flat. Lit is only for cards proven in this session; everywhere else is dark. */
    void draw(Canvas c, Paint paint, float x, float y, float width, boolean lit) {
        float s = width / (2 * HALF);
        c.save();
        c.translate(x, y);
        c.scale(s, s);
        paint.setStyle(Paint.Style.FILL);
        // Small lights need a deeper paper around them to be seen.
        paint.setColor(lit ? 0xFFD9701A : Look.PUMPKIN);
        c.drawPath(sleeve, paint);
        paint.setColor(lit ? Look.LIGHT : Look.FOREST);
        c.drawPath(eyes, paint);
        c.drawPath(mouth, paint);
        c.restore();
    }

    /** The unlit face as a picture beside a link. */
    static final class Picture extends Drawable {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final FaceArt art;
        private final int width;

        Picture(LinkFace face, int width) {
            art = new FaceArt(face);
            this.width = width;
        }

        @Override public int getIntrinsicWidth() { return width; }
        @Override public int getIntrinsicHeight() { return Math.round(width * (TOP + BOTTOM) / (2 * HALF)); }

        @Override public void draw(Canvas canvas) {
            Rect b = getBounds();
            art.draw(canvas, paint, b.exactCenterX(),
                    b.top + b.height() * TOP / (TOP + BOTTOM), b.width(), false);
        }

        @Override public void setAlpha(int alpha) { }
        @Override public void setColorFilter(ColorFilter filter) { }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }
}
