package best.tgs.cardwriter;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PathMeasure;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;
import android.os.Build;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.AttributeSet;
import android.view.View;

/**
 * The card on screen is the card in your hand.
 *
 * It sleeps while it waits, wakes when the phone reaches it, and its lantern
 * lights only for a scene that {@link Scene#lit()} says was proven by a full
 * readback. Drawing may trail the truth; it never leads it.
 */
public final class StageView extends View {
    private static final float W = 320, H = 216;
    private static final int[] PARTY = {Look.SUN, Look.SKY, Look.LILAC, Look.PINK};

    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint words = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF box = new RectF();
    private final Path sleeve = new Path();
    private final Path rim = new Path();
    private final Path eyes = new Path();
    private final Path mouth = new Path();
    private final Path part = new Path();
    private final PathMeasure measure = new PathMeasure();
    private final DashPathEffect ringDash = new DashPathEffect(new float[]{7, 6}, 0);
    private final DashPathEffect brokenDash = new DashPathEffect(new float[]{26, 22}, 8);
    private final DashPathEffect restDash = new DashPathEffect(new float[]{4, 6}, 0);

    /** x, y, rotation, scale, phone presence (1 here, 0 gone), sideways shift of the pair. */
    private final float[] from = new float[6];
    private final float[] to = new float[6];
    private final float[] now = new float[6];

    private Scene scene = Scene.NO_LINK;
    private Scene previous = Scene.NO_LINK;
    private long since;
    private long frozen = -1;
    private float fraction;
    private float shownFraction;
    private String slip = "";

    public StageView(Context context) {
        this(context, null);
    }

    public StageView(Context context, AttributeSet attributes) {
        super(context, attributes);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        glow.setShader(new RadialGradient(0, 0, 104,
                new int[]{0xE6FFF2A0, 0x8CFFEB7A, 0x00FFE66B}, new float[]{0, 0.55f, 1}, Shader.TileMode.CLAMP));
        words.setTextAlign(Paint.Align.CENTER);
        words.setColor(Look.INK);
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeCap(Paint.Cap.ROUND);
        line.setStrokeJoin(Paint.Join.ROUND);

        // The sleeve is the app icon's own shape: same crown, eyes and smile.
        sleeve.moveTo(-57, -36);
        sleeve.lineTo(-28.5f, -36); sleeve.lineTo(-17, -25); sleeve.lineTo(0, -36);
        sleeve.lineTo(17, -25); sleeve.lineTo(28.5f, -36); sleeve.lineTo(57, -36);
        sleeve.lineTo(57, 17); sleeve.quadTo(57, 36, 38, 36);
        sleeve.lineTo(-38, 36); sleeve.quadTo(-57, 36, -57, 17); sleeve.close();
        rim.moveTo(0, -36);
        rim.lineTo(17, -25); rim.lineTo(28.5f, -36); rim.lineTo(57, -36);
        rim.lineTo(57, 17); rim.quadTo(57, 36, 38, 36);
        rim.lineTo(-38, 36); rim.quadTo(-57, 36, -57, 17); rim.lineTo(-57, -36);
        rim.lineTo(-28.5f, -36); rim.lineTo(-17, -25); rim.close();
        measure.setPath(rim, false);
        eyes.moveTo(-40, -14); eyes.lineTo(-6, -14); eyes.lineTo(-11.5f, 8); eyes.lineTo(-40, 8); eyes.close();
        eyes.moveTo(6, -14); eyes.lineTo(40, -14); eyes.lineTo(40, 8); eyes.lineTo(11.5f, 8); eyes.close();
        mouth.moveTo(-28.5f, 16); mouth.lineTo(28.5f, 16);
        mouth.quadTo(23, 28, 0, 28); mouth.quadTo(-23, 28, -28.5f, 16); mouth.close();
        pose(scene, 0, to);
        System.arraycopy(to, 0, from, 0, 6);
    }

    void show(Scene next) {
        if (next == scene) return;
        sample(clock());
        System.arraycopy(now, 0, from, 0, 6);
        previous = scene;
        scene = next;
        since = SystemClock.uptimeMillis();
        if (next == Scene.CHECKING || !next.holding() && next.face != Scene.Face.HALF) fraction = shownFraction = 0;
        invalidate();
    }

    /** Replays the current scene, for a tap on the stage or a return to the app. */
    void replay() {
        since = SystemClock.uptimeMillis();
        System.arraycopy(to, 0, from, 0, 6);
        previous = scene;
        invalidate();
    }

    void progress(int done, int total) {
        fraction = total <= 0 ? 0 : Math.max(fraction, Math.min(1f, done / (float) total));
        invalidate();
    }

    /** The host shown on the paper slip that rises from a proven or read card. */
    void slip(String host) {
        slip = host == null ? "" : host;
        invalidate();
    }

    /** Draws one exact moment; used for reviewable, repeatable pictures. */
    void freezeAt(long millis) {
        frozen = millis;
        shownFraction = fraction;
        invalidate();
    }

    private boolean still() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) return !ValueAnimator.areAnimatorsEnabled();
        return Settings.Global.getFloat(getContext().getContentResolver(),
                Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f;
    }

    private long clock() {
        if (frozen >= 0) return frozen;
        return still() ? 60_000 : SystemClock.uptimeMillis() - since;
    }

    private static float ease(float t) {
        t = Math.max(0, Math.min(1, t));
        return 1 - (1 - t) * (1 - t) * (1 - t);
    }

    private static float span(long t, long start, long length) {
        return Math.max(0, Math.min(1, (t - start) / (float) length));
    }

    private static void set(float[] p, float x, float y, float rotation, float scale, float phone) {
        p[0] = x; p[1] = y; p[2] = rotation; p[3] = scale; p[4] = phone; p[5] = 0;
    }

    private void pose(Scene s, long t, float[] p) {
        switch (s) {
            case READY_WRITE:
            case READY_READ:
            case WAIT_SAME: {
                // Shows the gesture twice, then rests. No endless loop.
                long cycle = 2300, at = t - 500;
                float a = 0;
                if (at >= 0 && at < cycle * 2) {
                    long c = at % cycle;
                    a = c < 700 ? ease(c / 700f) : c < 1250 ? 1 : 1 - ease((c - 1250) / 650f);
                }
                set(p, 226 + (112 - 226) * a, 128 + (74 - 128) * a, 9 - 15 * a, 0.95f, 1);
                break;
            }
            case CHECKING:
            case WRITING:
            case PROVING:
                set(p, 112, 74, -6, 0.95f, 1);
                break;
            case WEAK: {
                float shiver = t < 360 ? (float) Math.sin(t / 360f * Math.PI * 6) * 2 : 0;
                set(p, 126 + shiver, 66, -1, 0.95f, 1);
                break;
            }
            case WRITTEN:
            case FINISHED:
                set(p, 160, 122, 0, 1.62f, 0);
                break;
            case ALREADY:
                set(p, 160, 122, 0, 1.45f, 0);
                break;
            case READ_LINK:
                set(p, 160, 124, 0, 1.4f, 0);
                break;
            case READ_BLANK:
            case READ_UNKNOWN:
            case UNFAMILIAR:
            case HIDDEN_DATA:
            case OTHER_CARD:
            case TOO_LONG:
            case PROTECTED:
            case UNSUPPORTED:
            case PROBLEM:
                set(p, 160, 114, -3, 1.35f, 0);
                break;
            case PARTIAL:
            case STILL_PARTIAL:
            case UNCONFIRMED:
                set(p, 206, 112, 10, 1.2f, 1);
                break;
            case SET_ASIDE:
            case ASIDE_CHANGED:
                set(p, 160, 118, 0, 1.2f, 0);
                break;
            default:
                set(p, 218, 124, 9, 0.95f, 1);
        }
    }

    private void sample(long t) {
        pose(scene, t, to);
        float a = ease(span(t, 0, scene.lit() ? 460 : scene.holding() ? 180 : 320));
        // Once the card arrives there is nothing beside the phone, so the pair moves to the middle.
        if (scene.holding()) to[5] = 50;
        for (int i = 0; i < 6; i++) now[i] = from[i] + (to[i] - from[i]) * a;
    }

    @Override protected void onDraw(Canvas canvas) {
        long t = clock();
        sample(t);
        float s = Math.min(getWidth() / W, getHeight() / H);
        canvas.save();
        canvas.translate((getWidth() - W * s) / 2, (getHeight() - H * s) / 2);
        canvas.scale(s, s);
        canvas.translate(now[5], 0);
        if (now[4] > 0.01f) phone(canvas, t);
        if (scene == Scene.SET_ASIDE || scene == Scene.ASIDE_CHANGED) tray(canvas, false);
        if (scene == Scene.WRITTEN || scene == Scene.FINISHED) rays(canvas, t);
        if (scene == Scene.UNFAMILIAR || scene == Scene.HIDDEN_DATA || scene == Scene.READ_UNKNOWN) oddments(canvas, t);
        if (scene == Scene.WAIT_SAME) place(canvas);
        card(canvas, t);
        if (scene == Scene.WEAK) arrows(canvas, t);
        if (scene == Scene.READY_READ || scene == Scene.READ_LINK) lens(canvas);
        if (scene == Scene.UNCONFIRMED) missingLight(canvas, t);
        if (scene == Scene.SET_ASIDE || scene == Scene.ASIDE_CHANGED) tray(canvas, true);
        canvas.restore();
        if (frozen < 0 && !still() && t < length()) postInvalidateOnAnimation();
    }

    private long length() {
        switch (scene) {
            case CHECKING: case WRITING: case PROVING: return Long.MAX_VALUE;
            case WEAK: return 5200;
            case READY_WRITE: case READY_READ: case WAIT_SAME: return 5200;
            default: return 1300;
        }
    }

    private void phone(Canvas c, long t) {
        c.save();
        c.translate(108 - (1 - now[4]) * 220, 109);
        c.rotate(-6);
        c.scale(0.92f, 0.92f);
        fill.setColor(0x29271F19);
        box.set(-46, -96, 54, 106);
        c.drawRoundRect(box, 19, 19, fill);
        fill.setColor(0xFF3A6B5D);
        box.set(-50, -101, 50, 101);
        c.drawRoundRect(box, 18, 18, fill);
        fill.setColor(Look.FOREST);
        box.set(-46.5f, -101, 50, 101);
        c.drawRoundRect(box, 17, 17, fill);
        fill.setColor(0xFF17382F);
        box.set(-42, -94, -16, -58);
        c.drawRoundRect(box, 10, 10, fill);
        fill.setColor(0xFF6FA9A0);
        c.drawCircle(-29, -84, 6, fill);
        c.drawCircle(-29, -68, 6, fill);
        boolean off = scene == Scene.NFC_OFF || scene == Scene.NO_NFC;
        if (scene != Scene.NO_NFC) {
            line.setStrokeWidth(2);
            line.setColor(off ? 0x66FFF4DE : 0xC8FFF4DE);
            line.setPathEffect(scene == Scene.WEAK ? brokenDash : ringDash);
            c.drawCircle(4, -44, 20, line);
            c.drawCircle(4, -44, 32, line);
            line.setPathEffect(null);
            if (scene.holding() && t < 320) {
                float a = span(t, 60, 260);
                line.setColor(Color.argb(Math.round(220 * (1 - a)), 255, 244, 222));
                line.setStrokeWidth(4);
                c.drawCircle(4, -44, 34 + 30 * a, line);
            }
        }
        c.restore();
    }

    private void card(Canvas c, long t) {
        boolean lit = scene.lit();
        float light = lit ? ease(span(t, 120, 260)) : 0;
        c.save();
        c.translate(now[0], now[1]);
        c.rotate(now[2]);
        c.scale(now[3], now[3]);
        if (lit) {
            glow.setAlpha(Math.round(255 * light));
            c.drawCircle(0, 0, 104, glow);
        }
        boolean strip = lit || scene == Scene.READ_LINK || scene == Scene.READ_BLANK || scene == Scene.TOO_LONG;
        if (strip) slip(c, ease(span(t, lit ? 220 : 160, 380)));

        boolean contact = scene.holding();
        c.save();
        c.translate(contact ? 1 : 2, contact ? 1.5f : 4);
        fill.setColor(0x2E271F19);
        c.drawPath(sleeve, fill);
        c.restore();
        // A die-cut paper border separates the pumpkin from every ground.
        line.setPathEffect(null);
        line.setStrokeWidth(7);
        line.setColor(Look.PAPER);
        c.drawPath(rim, line);
        fill.setColor(lit ? blend(Look.PUMPKIN, 0xFFFFB45C, light) : Look.PUMPKIN);
        c.drawPath(sleeve, fill);
        line.setStrokeWidth(1.6f);
        line.setColor(lit ? 0xFFFFC988 : 0xFFE98F35);
        for (int x : new int[]{-46, 0, 46}) {
            part.reset();
            part.moveTo(x * 0.92f, x == 0 ? -33 : -31);
            part.quadTo(x * 1.12f, 0, x * 0.86f, 32);
            c.drawPath(part, line);
        }
        face(c, t, light);
        progress(c, t);
        if (scene == Scene.PROTECTED) band(c, ease(span(t, 160, 240)));
        c.restore();
    }

    private void face(Canvas c, long t, float light) {
        Scene.Face face = scene.face;
        int dark = Look.FOREST;
        fill.setColor(dark);
        if (face == Scene.Face.ASLEEP) {
            sleeping(c, 1);
        } else if (face == Scene.Face.HALF) {
            float at = 0; // The rim carries the real fraction; the face only says "half".
            c.save();
            c.clipRect(-57, -36, at, 36);
            c.drawPath(eyes, fill);
            c.drawPath(mouth, fill);
            c.restore();
            c.save();
            c.clipRect(at, -36, 57, 36);
            sleeping(c, 1);
            c.restore();
        } else if (face == Scene.Face.PUZZLED) {
            c.save();
            c.clipRect(-57, -36, 0, 36);
            c.drawPath(eyes, fill);
            c.restore();
            c.save();
            c.translate(23, -3);
            c.scale(0.68f, 0.68f);
            c.translate(-23, 3);
            c.clipRect(0, -36, 80, 36);
            c.drawPath(eyes, fill);
            c.restore();
            line.setColor(dark);
            line.setStrokeWidth(4);
            part.reset();
            part.moveTo(-20, 21);
            part.quadTo(-10, 14, 0, 21);
            part.quadTo(10, 28, 20, 20);
            c.drawPath(part, line);
        } else {
            c.drawPath(eyes, fill);
            c.drawPath(mouth, fill);
            if (face == Scene.Face.LIT && light > 0) {
                fill.setColor(Color.argb(Math.round(255 * light), 255, 246, 184));
                c.drawPath(eyes, fill);
                fill.setColor(Color.argb(Math.round(255 * ease(span(t, 210, 220))), 255, 246, 184));
                c.drawPath(mouth, fill);
            }
        }
    }

    private void sleeping(Canvas c, float alpha) {
        line.setColor(Look.FOREST);
        line.setStrokeWidth(4);
        for (int side = -1; side <= 1; side += 2) {
            part.reset();
            part.moveTo(side * 34, -4);
            part.quadTo(side * 23, 6, side * 12, -4);
            c.drawPath(part, line);
        }
        part.reset();
        part.moveTo(-9, 19);
        part.quadTo(0, 22, 9, 19);
        c.drawPath(part, line);
    }

    /** The paper border is the progress track. A full ring is not yet a light. */
    private void progress(Canvas c, long t) {
        float length = measure.getLength();
        line.setStrokeWidth(4);
        boolean waiting = scene == Scene.CHECKING || scene == Scene.WEAK || scene == Scene.PROVING;
        if (scene == Scene.WRITING || scene == Scene.PROVING || scene == Scene.UNCONFIRMED
                || scene.face == Scene.Face.HALF) {
            float goal = scene == Scene.PROVING || scene == Scene.UNCONFIRMED ? 1 : fraction;
            shownFraction += (goal - shownFraction) * (frozen >= 0 || still() ? 1 : 0.35f);
            if (scene.face == Scene.Face.HALF) {
                line.setPathEffect(restDash);
                line.setColor(0x80214B40);
                c.drawPath(rim, line);
                line.setPathEffect(null);
            }
            part.reset();
            measure.getSegment(0, length * shownFraction, part, true);
            line.setColor(Look.FOREST);
            c.drawPath(part, line);
        }
        if (waiting) {
            float at = still() ? 0 : (t % 900) / 900f * length;
            part.reset();
            measure.getSegment(at, Math.min(length, at + 46), part, true);
            if (at + 46 > length) measure.getSegment(0, at + 46 - length, part, true);
            line.setColor(scene == Scene.PROVING ? Look.LIGHT : Look.FOREST);
            c.drawPath(part, line);
        }
    }

    /** The card inside the sleeve: the icon's own raised paper, with the host on it. */
    private void slip(Canvas c, float a) {
        c.save();
        c.translate(0, -36 + 20 * (1 - a));
        c.rotate(-5 * a);
        float half = scene == Scene.TOO_LONG ? 74 : 45;
        fill.setColor(0x24271F19);
        box.set(-half + 1, -19, half + 1, 24);
        c.drawRoundRect(box, 5, 5, fill);
        fill.setColor(Look.PAPER);
        box.set(-half, -21, half, 24);
        c.drawRoundRect(box, 5, 5, fill);
        String text = slip;
        if (!text.isEmpty() && scene != Scene.READ_BLANK) {
            words.setTypeface(Look.bold(getContext()));
            words.setTextSize(9.5f);
            float room = half * 2 - 10;
            float width = words.measureText(text);
            if (width > room) {
                words.setTextSize(Math.max(6f, 9.5f * room / width));
                while (words.measureText(text) > room && text.length() > 4) {
                    text = text.substring(0, text.length() - 2) + "\u2026";
                }
            }
            c.drawText(text, 0, -8, words);
        }
        c.restore();
    }

    private void band(Canvas c, float a) {
        c.save();
        c.clipRect(-62, -44, 62, 44);
        c.translate(0, 50 * (1 - a));
        fill.setColor(Look.FOREST);
        box.set(-61, 4, 61, 46);
        c.drawRoundRect(box, 6, 6, fill);
        fill.setColor(Look.CREAM);
        box.set(-10, 17, 10, 31);
        c.drawRoundRect(box, 3, 3, fill);
        line.setColor(Look.CREAM);
        line.setStrokeWidth(3);
        box.set(-6, 9, 6, 23);
        c.drawArc(box, 180, 180, false, line);
        c.restore();
    }

    private void rays(Canvas c, long t) {
        float a = span(t, 260, 620);
        if (a <= 0 || a >= 1) return;
        c.save();
        c.translate(160, 122);
        for (int i = 0; i < 14; i++) {
            c.save();
            c.rotate(i * 360f / 14 + 8);
            c.translate(0, -(84 + 40 * ease(a)));
            fill.setColor(PARTY[i % PARTY.length]);
            fill.setAlpha(Math.round(255 * (1 - a * a)));
            box.set(-3.5f, -11, 3.5f, 11);
            c.drawRoundRect(box, 3, 3, fill);
            c.restore();
        }
        fill.setAlpha(255);
        c.restore();
    }

    private void oddments(Canvas c, long t) {
        fill.setColor(Look.SKY);
        float a = ease(span(t, 120, 260));
        c.save(); c.translate(74, 66); c.rotate(-18); c.scale(a, a);
        box.set(-15, -15, 15, 15); c.drawRoundRect(box, 3, 3, fill); c.restore();
        fill.setColor(Look.PINK);
        a = ease(span(t, 180, 260));
        c.drawCircle(246, 58, 15 * a, fill);
        line.setColor(Look.FOREST);
        line.setStrokeWidth(6);
        a = ease(span(t, 240, 260));
        c.save(); c.translate(256, 172); c.scale(a, a);
        part.reset(); part.moveTo(-22, 0); part.quadTo(-12, -18, 0, 0); part.quadTo(12, 18, 22, -2);
        c.drawPath(part, line); c.restore();
    }

    private void place(Canvas c) {
        c.save(); c.translate(112, 74); c.rotate(-6); c.scale(0.95f, 0.95f);
        line.setPathEffect(ringDash); line.setColor(Look.PAPER); line.setStrokeWidth(3);
        c.drawPath(rim, line); line.setPathEffect(null); c.restore();
    }

    private void arrows(Canvas c, long t) {
        float push = t < 4800 ? (float) Math.max(0, Math.sin(t / 1200f * Math.PI * 2)) * 5 : 0;
        line.setColor(Look.INK);
        line.setStrokeWidth(5);
        c.save(); c.translate(218 - push, 44 + push); c.rotate(-32);
        c.drawLine(30, 0, 2, 0, line); c.drawLine(2, 0, 13, -10, line); c.drawLine(2, 0, 13, 10, line);
        c.restore();
    }

    private void lens(Canvas c) {
        c.save();
        c.translate(now[0] + 58 * now[3], now[1] + 26 * now[3]);
        line.setColor(Look.FOREST);
        line.setStrokeWidth(8);
        c.drawLine(15, 15, 30, 30, line);
        fill.setColor(0x66FFFFFF);
        c.drawCircle(0, 0, 19, fill);
        line.setStrokeWidth(5);
        c.drawCircle(0, 0, 19, line);
        c.restore();
    }

    private void missingLight(Canvas c, long t) {
        line.setPathEffect(ringDash);
        line.setColor(Look.INK);
        line.setStrokeWidth(3);
        box.set(256, 24, 300, 68);
        c.drawArc(box, -90, 360 * ease(span(t, 200, 400)), false, line);
        line.setPathEffect(null);
        words.setTypeface(Look.bold(getContext()));
        words.setTextSize(24);
        c.drawText("?", 278, 55, words);
    }

    private void tray(Canvas c, boolean front) {
        fill.setColor(front ? Look.FOREST : 0xFF17382F);
        if (front) box.set(56, 148, 264, 190); else box.set(66, 126, 254, 176);
        c.drawRoundRect(box, 12, 12, fill);
    }

    private static int blend(int a, int b, float t) {
        return Color.rgb(Math.round(Color.red(a) + (Color.red(b) - Color.red(a)) * t),
                Math.round(Color.green(a) + (Color.green(b) - Color.green(a)) * t),
                Math.round(Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t));
    }
}
