package com.videowall.live;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import android.graphics.Bitmap;
import android.graphics.Canvas;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.GraphicsMode;

import java.io.File;
import java.io.FileOutputStream;

/** Asli Android Canvas pe frames draw karke PNG save karta hai (build/renders/). */
@RunWith(RobolectricTestRunner.class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = 34)
public class CountdownRendererTest {
    private static final int W = 540, H = 1200;
    private static final long T = 1_000_000_000L;

    @Test
    public void rendersCountdownThenFireworks() throws Exception {
        CountdownRenderer r = new CountdownRenderer(T);
        Bitmap bmp = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(bmp);
        r.setSize(W, H);

        long sevenDays = 7L * 86400_000 - 3 * 3600_000 - 25 * 60_000 - 17_400;
        r.draw(c, T - sevenDays);
        save(bmp, "1_countdown");
        assertFalse(r.isCelebrating());

        r.draw(c, T - 3_300);
        save(bmp, "2_last_seconds");

        // 0 hone ke baad ~1.6 sec tak frames chalao
        for (long t = T; t < T + 1_600; t += 16) r.draw(c, t);
        assertTrue(r.isCelebrating());
        save(bmp, "3_fireworks");
        for (long t = T + 1_600; t < T + 4_000; t += 16) r.draw(c, t);
        save(bmp, "4_fireworks_later");
    }

    private static void save(Bitmap b, String name) throws Exception {
        File dir = new File("build/renders");
        dir.mkdirs();
        try (FileOutputStream out = new FileOutputStream(new File(dir, name + ".png"))) {
            b.compress(Bitmap.CompressFormat.PNG, 100, out);
        }
    }
}
