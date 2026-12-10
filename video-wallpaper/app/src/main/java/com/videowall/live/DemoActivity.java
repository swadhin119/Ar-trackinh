package com.videowall.live;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;

/** Test ke liye: 10 second ka countdown, phir patake. */
public class DemoActivity extends Activity {

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        setContentView(new DemoView(this, System.currentTimeMillis() + 10_500));
    }

    private static final class DemoView extends View {
        private final CountdownRenderer renderer;

        DemoView(Context c, long target) {
            super(c);
            renderer = new CountdownRenderer(target);
            setLayerType(LAYER_TYPE_SOFTWARE, null); // wallpaper jaisa hi rendering
        }

        @Override
        protected void onSizeChanged(int w, int h, int ow, int oh) {
            renderer.setSize(w, h);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            renderer.draw(canvas, System.currentTimeMillis());
            postInvalidateOnAnimation();
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (e.getAction() == MotionEvent.ACTION_DOWN) renderer.tap(e.getX(), e.getY());
            return true;
        }
    }
}
