package com.videowall.live;

import android.graphics.Bitmap;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.Iterator;
import java.util.List;
import java.util.Random;

/** Avengers: Doomsday countdown draw karta hai, aur time khatam hote hi patake chalata hai. */
final class CountdownRenderer {

    /** Release: 17 Dec 2026, raat 12 baje (phone ka local time). */
    static long releaseMillis() {
        Calendar c = Calendar.getInstance();
        c.clear();
        c.set(2026, Calendar.DECEMBER, 17, 0, 0, 0);
        return c.getTimeInMillis();
    }

    private static final int[] COLORS = {
            0xFFFF3B3B, 0xFFFFC93C, 0xFF3CC8FF, 0xFFB45CFF,
            0xFF4CFF8A, 0xFFFF7AD9, 0xFFFFFFFF, 0xFFFF8A2B
    };

    private final long target;
    private final Random rnd = new Random();
    private int w, h;
    private Bitmap bg;
    private long lastFrame;
    private boolean celebrating;
    private float nextRocketIn;
    private float flash;

    private final Paint titlePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint bigPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint labelPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint ringPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint ringGlow = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint arcPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fxPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint flashPaint = new Paint();

    private final List<Rocket> rockets = new ArrayList<>();
    private final List<Spark> sparks = new ArrayList<>();

    private static final class Rocket {
        float x, y, px, py, vx, vy, burstY;
        int color;
        boolean big;
    }

    private static final class Spark {
        float x, y, px, py, vx, vy, life, maxLife, size;
        int color;
        boolean twinkle;
    }

    CountdownRenderer(long targetMillis) {
        target = targetMillis;
        Typeface bold = Typeface.create("sans-serif", Typeface.BOLD);
        Typeface black = Typeface.create("sans-serif-black", Typeface.NORMAL);

        titlePaint.setTypeface(bold);
        titlePaint.setColor(0xFFEDEDF2);
        titlePaint.setTextAlign(Paint.Align.CENTER);
        titlePaint.setLetterSpacing(0.22f);

        bigPaint.setTypeface(black);
        bigPaint.setColor(0xFFFFEBE1);
        bigPaint.setTextAlign(Paint.Align.CENTER);
        bigPaint.setFontFeatureSettings("tnum"); // digits hilte nahi

        labelPaint.setTypeface(bold);
        labelPaint.setTextAlign(Paint.Align.CENTER);
        labelPaint.setLetterSpacing(0.18f);

        ringPaint.setStyle(Paint.Style.STROKE);
        ringPaint.setColor(0xFFE63C3C);
        ringGlow.setStyle(Paint.Style.STROKE);
        ringGlow.setColor(0xAAC81E28);
        arcPaint.setStyle(Paint.Style.STROKE);
        arcPaint.setStrokeCap(Paint.Cap.ROUND);
        arcPaint.setColor(0xFFFFD2C8);

        fxPaint.setStrokeCap(Paint.Cap.ROUND);
        fxPaint.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.ADD));
        flashPaint.setColor(Color.WHITE);
    }

    boolean isCelebrating() { return celebrating; }

    void setSize(int width, int height) {
        if (width <= 0 || height <= 0 || (width == w && height == h)) return;
        w = width;
        h = height;
        bg = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bg);
        c.drawColor(0xFF08040E);
        Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        p.setShader(new RadialGradient(w / 2f, h * 0.45f, Math.max(w, h) * 0.6f,
                new int[]{0xFF5E1238, 0xFF2A0A20, 0xFF08040E}, new float[]{0f, 0.45f, 1f},
                Shader.TileMode.CLAMP));
        c.drawRect(0, 0, w, h, p);
        p.setShader(null);
        Random r = new Random(7);
        for (int i = 0; i < 320; i++) {
            int a = 90 + r.nextInt(166);
            p.setColor(Color.argb(a, 255, 255, 255));
            c.drawCircle(r.nextFloat() * w, r.nextFloat() * h, r.nextFloat() < 0.85f ? 1.2f : 2.4f, p);
        }

        float ringW = w * 0.012f;
        ringPaint.setStrokeWidth(ringW);
        ringGlow.setStrokeWidth(ringW * 4);
        ringGlow.setMaskFilter(new BlurMaskFilter(ringW * 5, BlurMaskFilter.Blur.NORMAL));
        arcPaint.setStrokeWidth(ringW * 0.9f);
        titlePaint.setTextSize(w * 0.105f);
        lastFrame = 0;
    }

    /** Screen pe tap karne se celebration ke time ek extra patakha. */
    void tap(float x, float y) {
        if (!celebrating) return;
        Rocket r = newRocket();
        r.x = r.px = x;
        r.burstY = Math.min(y, h * 0.6f);
        rockets.add(r);
    }

    void draw(Canvas c, long now) {
        if (w == 0) setSize(c.getWidth(), c.getHeight());
        float dt = lastFrame == 0 ? 0.016f : Math.min(0.05f, (now - lastFrame) / 1000f);
        lastFrame = now;

        c.drawBitmap(bg, 0, 0, null);
        long left = target - now;

        if (left > 0) {
            drawCountdown(c, left);
        } else {
            if (!celebrating) startCelebration();
            updateFireworks(dt);
            drawFireworks(c);          // patake text ke peeche
            drawCelebration(c, now);
            if (flash > 0) {
                flashPaint.setAlpha((int) (flash * 90));
                c.drawRect(0, 0, w, h, flashPaint);
                flash = Math.max(0, flash - dt * 3);
            }
        }
    }

    // ---------------- countdown ----------------

    private void drawCountdown(Canvas c, long left) {
        float cx = w / 2f, cy = h * 0.46f, rad = w * 0.38f;
        long secs = (left + 999) / 1000; // 0.4 sec bache to "1" dikhe
        long d = secs / 86400, hh = (secs / 3600) % 24, mm = (secs / 60) % 60, ss = secs % 60;
        float frac = (left % 1000) / 1000f; // har second ka progress

        c.drawText("AVENGERS", cx, cy - rad - w * 0.1f, titlePaint);
        c.drawText("DOOMSDAY", cx, cy + rad + w * 0.2f, titlePaint);

        c.drawCircle(cx, cy, rad, ringGlow);
        c.drawCircle(cx, cy, rad, ringPaint);
        RectF oval = new RectF(cx - rad, cy - rad, cx + rad, cy + rad);
        c.drawArc(oval, -90, 360f * frac, false, arcPaint);

        if (secs <= 10) {
            // aakhri 10 second: bada number, har second pe dhadakta hua
            float pulse = 1f + 0.25f * frac;
            bigPaint.setTextSize(w * 0.42f * pulse);
            bigPaint.setColor(secs <= 3 ? 0xFFFF5A5A : 0xFFFFEBE1);
            drawCentered(c, String.valueOf(secs), cx, cy, bigPaint);
            bigPaint.setColor(0xFFFFEBE1);
        } else {
            bigPaint.setTextSize(w * 0.25f);
            String days = d < 10 ? "0" + d : String.valueOf(d);
            drawCentered(c, days, cx, cy - rad * 0.28f, bigPaint);

            labelPaint.setColor(0xFFF04646);
            labelPaint.setTextSize(w * 0.05f);
            c.drawText(d == 1 ? "DAY" : "DAYS", cx, cy + rad * 0.12f, labelPaint);

            // HH : MM : SS, har label apne number ke theek neeche
            bigPaint.setTextSize(w * 0.1f);
            float colon = bigPaint.measureText(" : ");
            float group = bigPaint.measureText("00");
            float step = group + colon;
            float ty = cy + rad * 0.48f;
            c.drawText(two(hh), cx - step, ty, bigPaint);
            c.drawText(":", cx - step / 2f, ty, bigPaint);
            c.drawText(two(mm), cx, ty, bigPaint);
            c.drawText(":", cx + step / 2f, ty, bigPaint);
            c.drawText(two(ss), cx + step, ty, bigPaint);

            labelPaint.setColor(0xFFA79FB2);
            labelPaint.setTextSize(w * 0.028f);
            float ly = cy + rad * 0.64f;
            c.drawText("HRS", cx - step, ly, labelPaint);
            c.drawText("MIN", cx, ly, labelPaint);
            c.drawText("SEC", cx + step, ly, labelPaint);
        }

        labelPaint.setColor(0xFFC8BEC8);
        labelPaint.setTextSize(w * 0.04f);
        c.drawText("17 . 12 . 2026", cx, cy + rad + w * 0.3f, labelPaint);
    }

    // ---------------- celebration ----------------

    private void startCelebration() {
        celebrating = true;
        flash = 1f;
        for (int i = 0; i < 7; i++) {
            Rocket r = newRocket();
            r.big = i % 2 == 0;
            r.y = r.py = h + i * h * 0.06f; // ek ke baad ek upar aate hain
            rockets.add(r);
        }
        nextRocketIn = 1.2f;
    }

    private void drawCelebration(Canvas c, long now) {
        float cx = w / 2f, cy = h * 0.46f;
        c.drawText("AVENGERS", cx, h * 0.18f, titlePaint);
        float pulse = 1f + 0.04f * (float) Math.sin(now / 250.0);
        bigPaint.setTextSize(w * 0.26f * pulse);
        drawCentered(c, "OUT", cx, cy - w * 0.08f, bigPaint);
        drawCentered(c, "NOW", cx, cy + w * 0.17f, bigPaint);
        c.drawText("DOOMSDAY", cx, cy + w * 0.5f, titlePaint);
        labelPaint.setColor(0xFFF04646);
        labelPaint.setTextSize(w * 0.045f);
        c.drawText("🎆  IN CINEMAS  🎆", cx, cy + w * 0.62f, labelPaint);
    }

    private Rocket newRocket() {
        Rocket r = new Rocket();
        r.x = r.px = w * (0.15f + rnd.nextFloat() * 0.7f);
        r.y = r.py = h;
        r.vx = (rnd.nextFloat() - 0.5f) * w * 0.15f;
        r.vy = -h * (0.9f + rnd.nextFloat() * 0.35f);
        r.burstY = h * (0.12f + rnd.nextFloat() * 0.35f);
        r.color = COLORS[rnd.nextInt(COLORS.length)];
        r.big = rnd.nextFloat() < 0.3f;
        return r;
    }

    private void burst(Rocket r) {
        int n = r.big ? 140 : 80;
        float speed = h * (r.big ? 0.42f : 0.3f);
        int second = COLORS[rnd.nextInt(COLORS.length)];
        boolean ring = rnd.nextFloat() < 0.3f;
        for (int i = 0; i < n; i++) {
            Spark s = new Spark();
            s.x = s.px = r.x;
            s.y = s.py = r.y;
            double ang = (Math.PI * 2 * i) / n + rnd.nextFloat() * 0.1;
            float sp = ring ? speed * (0.9f + rnd.nextFloat() * 0.1f) : speed * (0.25f + rnd.nextFloat() * 0.75f);
            s.vx = (float) Math.cos(ang) * sp;
            s.vy = (float) Math.sin(ang) * sp;
            s.maxLife = s.life = 1.1f + rnd.nextFloat() * 0.9f;
            s.color = rnd.nextFloat() < 0.75f ? r.color : second;
            s.size = w * (0.004f + rnd.nextFloat() * 0.004f);
            s.twinkle = rnd.nextFloat() < 0.35f;
            sparks.add(s);
        }
        flash = Math.max(flash, r.big ? 0.45f : 0.2f);
    }

    private void updateFireworks(float dt) {
        nextRocketIn -= dt;
        if (nextRocketIn <= 0) {
            rockets.add(newRocket());
            if (rnd.nextFloat() < 0.25f) rockets.add(newRocket()); // kabhi kabhi do saath
            nextRocketIn = 0.25f + rnd.nextFloat() * 0.55f;
        }

        float g = h * 0.35f;
        Iterator<Rocket> ri = rockets.iterator();
        while (ri.hasNext()) {
            Rocket r = ri.next();
            r.px = r.x;
            r.py = r.y;
            r.x += r.vx * dt;
            r.y += r.vy * dt;
            r.vy += g * 0.5f * dt;
            if (r.y <= r.burstY || r.vy >= 0) {
                burst(r);
                ri.remove();
            }
        }

        float drag = (float) Math.pow(0.35, dt);
        Iterator<Spark> si = sparks.iterator();
        while (si.hasNext()) {
            Spark s = si.next();
            s.px = s.x;
            s.py = s.y;
            s.vx *= drag;
            s.vy = s.vy * drag + g * dt;
            s.x += s.vx * dt;
            s.y += s.vy * dt;
            s.life -= dt;
            if (s.life <= 0) si.remove();
        }
    }

    private void drawFireworks(Canvas c) {
        for (Rocket r : rockets) {
            fxPaint.setColor(0xFFFFE6B0);
            fxPaint.setStrokeWidth(w * 0.007f);
            c.drawLine(r.px, r.py + (r.py - r.y) * 2, r.x, r.y, fxPaint);
            c.drawCircle(r.x, r.y, w * 0.005f, fxPaint);
        }
        for (Spark s : sparks) {
            float t = s.life / s.maxLife;
            float a = t * t;
            if (s.twinkle && rnd.nextFloat() < 0.3f) a *= 0.2f;
            fxPaint.setColor(s.color);
            fxPaint.setAlpha((int) (255 * Math.min(1f, a * 1.3f)));
            fxPaint.setStrokeWidth(s.size * (0.6f + t));
            c.drawLine(s.px - (s.x - s.px) * 2, s.py - (s.y - s.py) * 2, s.x, s.y, fxPaint);
        }
    }

    // ---------------- helpers ----------------

    private static String two(long v) { return v < 10 ? "0" + v : String.valueOf(v); }

    private static void drawCentered(Canvas c, String s, float x, float y, Paint p) {
        Paint.FontMetrics fm = p.getFontMetrics();
        c.drawText(s, x, y - (fm.ascent + fm.descent) / 2f, p);
    }
}
