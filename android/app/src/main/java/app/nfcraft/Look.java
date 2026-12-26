package app.nfcraft;

import android.content.Context;
import android.content.res.ColorStateList;
import android.content.res.TypedArray;
import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.os.Build;
import android.util.TypedValue;
import android.view.View;
import android.widget.TextView;

import java.util.Random;

/** Colours, type and paper. Every text pair here is checked for contrast in LookTest. */
final class Look {
    static final int INK = 0xFF271F19;
    static final int CREAM = 0xFFFFF4DE;
    static final int PAPER = 0xFFFFFDF8;
    static final int FOREST = 0xFF214B40;
    static final int SOFT = 0xFF5B5048;
    static final int ERROR = 0xFFA8371A;
    static final int TRACK = 0xFFF2E2C4;
    static final int PUMPKIN = 0xFFF9A24B;
    static final int LIGHT = 0xFFFFF6B8;

    static final int SKY = 0xFF9FD4F5;
    static final int LILAC = 0xFFCDBBFF;
    static final int SUN = 0xFFFFD84D;
    static final int LEAF = 0xFF7EDC8B;
    static final int ORANGE = 0xFFFFB25E;
    static final int PINK = 0xFFFF9DB8;
    static final int CORAL = 0xFFFF8A70;
    static final int BUTTER = 0xFFFFE7A3;

    private static Typeface body;
    private static Typeface bold;
    private static Typeface mono;

    private Look() { }

    static int dp(Context context, float value) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value,
                context.getResources().getDisplayMetrics()));
    }

    static Typeface body(Context context) {
        if (body == null) body = variable(context, 460);
        return body;
    }

    static Typeface bold(Context context) {
        if (bold == null) bold = variable(context, 760);
        return bold;
    }

    /** Only for links and card IDs, where telling l from 1 matters. */
    static Typeface mono(Context context) {
        if (mono == null) mono = Typeface.createFromAsset(context.getAssets(), "fonts/SpaceMono-Regular.ttf");
        return mono;
    }

    private static Typeface variable(Context context, int weight) {
        String asset = "fonts/BricolageGrotesque.ttf";
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                Typeface face = new Typeface.Builder(context.getAssets(), asset)
                        .setFontVariationSettings("'wght' " + weight).setWeight(weight).build();
                if (face != null) return face;
            } catch (RuntimeException ignored) {
                // Fall through to the synthetic weight below.
            }
        }
        Typeface base = Typeface.createFromAsset(context.getAssets(), asset);
        return weight >= 700 ? Typeface.create(base, Typeface.BOLD) : base;
    }

    /** The one filled button a state may have. */
    static void primary(TextView button) {
        shape(button, FOREST, 0x33FFF4DE, 26);
        button.setTextColor(CREAM);
        button.setTypeface(bold(button.getContext()));
    }

    /** A text button: a full touch target with no box around it. */
    static void quiet(TextView button) {
        shape(button, Color.TRANSPARENT, 0x22214B40, 14);
        button.setTextColor(FOREST);
        button.setTypeface(bold(button.getContext()));
    }

    private static void shape(TextView view, int fill, int ripple, int radius) {
        GradientDrawable face = rounded(view.getContext(), fill, radius);
        view.setBackgroundTintList(null);
        view.setBackground(new RippleDrawable(ColorStateList.valueOf(ripple), face,
                rounded(view.getContext(), Color.WHITE, radius)));
        view.setStateListAnimator(null);
        view.setAllCaps(false);
        view.setLetterSpacing(0);
    }

    static GradientDrawable rounded(Context context, int fill, float radius) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(fill);
        shape.setCornerRadius(dp(context, radius));
        return shape;
    }

    static void unbounded(View view) {
        TypedArray a = view.getContext().obtainStyledAttributes(
                new int[]{android.R.attr.selectableItemBackgroundBorderless});
        view.setBackground(a.getDrawable(0));
        a.recycle();
    }

    /** Relative luminance contrast, as WCAG defines it. */
    static double contrast(int a, int b) {
        double x = luminance(a), y = luminance(b);
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
    }

    private static double luminance(int color) {
        return 0.2126 * linear((color >> 16) & 255) + 0.7152 * linear((color >> 8) & 255)
                + 0.0722 * linear(color & 255);
    }

    private static double linear(int channel) {
        double c = channel / 255.0;
        return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    /** Coloured paper with a hand-cut lower edge and a little grain. */
    static final class Ground extends Drawable {
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint grain = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path edge = new Path();
        private final float unit;
        private final boolean cut;
        private float[] dots = new float[0];

        Ground(Context context, boolean cut) {
            this.unit = dp(context, 1);
            this.cut = cut;
            shade.setColor(0x1A271F19);
            grain.setColor(0x0F271F19);
        }

        void setColor(int color) {
            fill.setColor(color);
            invalidateSelf();
        }

        @Override protected void onBoundsChange(Rect b) {
            // Seeded, so the paper is the same sheet every time it is drawn.
            Random random = new Random(213215216);
            edge.reset();
            edge.moveTo(b.left, b.top);
            edge.lineTo(b.right, b.top);
            if (cut) {
                int bumps = Math.max(8, Math.round(b.width() / (30 * unit)));
                float step = b.width() / (float) bumps;
                float base = b.bottom - 9 * unit;
                edge.lineTo(b.right, base);
                for (int i = bumps; i > 0; i--) {
                    float deep = (6 + random.nextFloat() * 2.4f) * unit;
                    edge.quadTo(b.left + (i - 0.5f + (random.nextFloat() - 0.5f) * 0.2f) * step,
                            base + deep * 2, b.left + (i - 1) * step, base + (random.nextFloat() - 0.5f) * unit);
                }
            } else {
                edge.lineTo(b.right, b.bottom);
                edge.lineTo(b.left, b.bottom);
            }
            edge.close();
            float area = b.width() / unit * (b.height() / unit);
            dots = new float[Math.min(1200, Math.round(area / 160)) * 2];
            for (int i = 0; i < dots.length; i += 2) {
                dots[i] = b.left + random.nextFloat() * b.width();
                dots[i + 1] = b.top + random.nextFloat() * (b.height() - 10 * unit);
            }
        }

        @Override public void draw(Canvas canvas) {
            if (cut) {
                canvas.save();
                canvas.translate(0, 2.5f * unit);
                canvas.drawPath(edge, shade);
                canvas.restore();
            }
            canvas.drawPath(edge, fill);
            grain.setStrokeCap(Paint.Cap.ROUND);
            grain.setStrokeWidth(1.6f * unit);
            canvas.drawPoints(dots, grain);
        }

        @Override public void setAlpha(int alpha) { }
        @Override public void setColorFilter(ColorFilter filter) { }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }

    /** The paper luggage tag that carries the link. */
    static final class Tag extends Drawable {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path shape = new Path();
        private final float unit;
        private Drawable face;

        Tag(Context context) {
            unit = dp(context, 1);
            // Shadows need a software layer before API 28, so the shade is a second shape.
            shape.setFillType(Path.FillType.EVEN_ODD);
        }

        @Override protected void onBoundsChange(Rect b) {
            float cut = 18 * unit, r = 14 * unit, bottom = b.bottom - 4 * unit;
            shape.reset();
            shape.moveTo(b.left + cut, b.top);
            shape.lineTo(b.right - r, b.top);
            shape.quadTo(b.right, b.top, b.right, b.top + r);
            shape.lineTo(b.right, bottom - r);
            shape.quadTo(b.right, bottom, b.right - r, bottom);
            shape.lineTo(b.left + cut, bottom);
            shape.lineTo(b.left, bottom - cut);
            shape.lineTo(b.left, b.top + cut);
            shape.close();
            shape.addCircle(b.left + 19 * unit, (b.top + bottom) / 2, 5.5f * unit, Path.Direction.CW);
        }

        /** The face this link has, unlit, at the far end of the tag; none without a link. */
        void setFace(Drawable face) {
            this.face = face;
            invalidateSelf();
        }

        @Override public void draw(Canvas canvas) {
            canvas.save();
            canvas.translate(0, 3 * unit);
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(0x24271F19);
            canvas.drawPath(shape, paint);
            canvas.restore();
            paint.setColor(PAPER);
            canvas.drawPath(shape, paint);
            Rect b = getBounds();
            paint.setStyle(Paint.Style.STROKE);
            paint.setStrokeWidth(2.5f * unit);
            paint.setColor(PUMPKIN);
            canvas.drawCircle(b.left + 19 * unit, (b.top + b.bottom - 4 * unit) / 2, 7 * unit, paint);
            if (face == null) return;
            int width = face.getIntrinsicWidth(), height = face.getIntrinsicHeight();
            int left = Math.round(b.right - 14 * unit) - width;
            int top = Math.round((b.top + b.bottom - 4 * unit - height) / 2);
            face.setBounds(left, top, left + width, top + height);
            face.draw(canvas);
        }

        @Override public void setAlpha(int alpha) { }
        @Override public void setColorFilter(ColorFilter filter) { }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }
}
