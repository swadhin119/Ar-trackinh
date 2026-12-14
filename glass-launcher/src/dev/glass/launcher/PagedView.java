// SPDX-License-Identifier: GPL-3.0-or-later
package dev.glass.launcher;

import android.content.Context;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.animation.DecelerateInterpolator;
import android.widget.OverScroller;

/**
 * Pages side by side, one screen wide each, that snap as they are swiped. A downward swipe
 * that starts here asks for search; a long press on empty space asks for the home menu.
 */
final class PagedView extends ViewGroup {
    interface Listener {
        void onPage(int page, int count);
        void onSwipeDown();
        void onLongPressEmpty();
    }

    private final OverScroller scroller;
    private final int slop, minFling, maxFling;
    private VelocityTracker velocity;
    private float downX, downY, lastX;
    private boolean dragging, vertical;
    private int page;
    private Listener listener;
    private final Runnable longPress = () -> {
        if (!dragging && !vertical && listener != null) {
            performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
            listener.onLongPressEmpty();
        }
    };

    PagedView(Context c) {
        super(c);
        scroller = new OverScroller(c, new DecelerateInterpolator(1.6f));
        ViewConfiguration vc = ViewConfiguration.get(c);
        slop = vc.getScaledTouchSlop();
        minFling = vc.getScaledMinimumFlingVelocity() * 4;
        maxFling = vc.getScaledMaximumFlingVelocity();
        setClipChildren(false);
    }

    void setListener(Listener l) { listener = l; }

    int page() { return page; }

    @Override
    protected void onMeasure(int w, int h) {
        int width = MeasureSpec.getSize(w), height = MeasureSpec.getSize(h);
        int cw = MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY);
        int ch = MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY);
        for (int i = 0; i < getChildCount(); i++) getChildAt(i).measure(cw, ch);
        setMeasuredDimension(width, height);
    }

    @Override
    protected void onLayout(boolean changed, int l, int t, int r, int b) {
        int w = r - l, h = b - t;
        for (int i = 0; i < getChildCount(); i++) getChildAt(i).layout(i * w, 0, (i + 1) * w, h);
        if (changed) {
            scroller.forceFinished(true);
            page = Math.min(page, Math.max(0, getChildCount() - 1));
            scrollTo(page * w, 0);
        }
    }

    @Override
    public boolean onInterceptTouchEvent(MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                downY = e.getY();
                vertical = false;
                dragging = !scroller.isFinished();
                if (dragging) scroller.forceFinished(true);
                track(e);
                return dragging;
            case MotionEvent.ACTION_MOVE: {
                track(e);
                float dx = e.getX() - downX, dy = e.getY() - downY;
                if (!dragging && !vertical) {
                    if (Math.abs(dx) > slop && Math.abs(dx) > Math.abs(dy)) {
                        dragging = true;
                        lastX = e.getX();
                        getParent().requestDisallowInterceptTouchEvent(true);
                        return true;
                    }
                    if (dy > slop * 2 && dy > Math.abs(dx) * 1.5f) {
                        vertical = true;
                        if (listener != null) listener.onSwipeDown();
                        return true;
                    }
                }
                return dragging;
            }
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                release();
                break;
        }
        return dragging;
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        track(e);
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = lastX = e.getX();
                downY = e.getY();
                vertical = false;
                postDelayed(longPress, ViewConfiguration.getLongPressTimeout());
                return true;
            case MotionEvent.ACTION_MOVE:
                if (Math.abs(e.getX() - downX) > slop || Math.abs(e.getY() - downY) > slop)
                    removeCallbacks(longPress);
                if (vertical) return true;
                if (!dragging && Math.abs(e.getX() - downX) > slop) dragging = true;
                if (dragging) {
                    float dx = lastX - e.getX();
                    lastX = e.getX();
                    int max = Math.max(0, (getChildCount() - 1) * getWidth());
                    float x = getScrollX() + dx;
                    // Resist past the first and last page.
                    if (x < 0 || x > max) x = getScrollX() + dx * 0.35f;
                    scrollTo(Math.round(x), 0);
                } else if (!vertical && e.getY() - downY > slop * 2) {
                    vertical = true;
                    if (listener != null) listener.onSwipeDown();
                }
                return true;
            case MotionEvent.ACTION_UP:
                if (dragging) {
                    velocity.computeCurrentVelocity(1000, maxFling);
                    float vx = velocity.getXVelocity();
                    int w = Math.max(1, getWidth());
                    int target = Math.round((float) getScrollX() / w);
                    if (vx < -minFling) target = (int) Math.floor((float) getScrollX() / w) + 1;
                    else if (vx > minFling) target = (int) Math.ceil((float) getScrollX() / w) - 1;
                    snapTo(target);
                } else if (!vertical) {
                    performClick();
                }
                release();
                return true;
            case MotionEvent.ACTION_CANCEL:
                if (dragging) snapTo(Math.round((float) getScrollX() / Math.max(1, getWidth())));
                release();
                return true;
        }
        return true;
    }

    @Override
    public boolean performClick() { return super.performClick(); }

    void snapTo(int target) {
        target = Math.max(0, Math.min(getChildCount() - 1, target));
        int dx = target * getWidth() - getScrollX();
        int duration = Math.min(420, 180 + Math.abs(dx) * 240 / Math.max(1, getWidth()));
        scroller.startScroll(getScrollX(), 0, dx, 0, duration);
        if (target != page) {
            page = target;
            if (listener != null) listener.onPage(page, getChildCount());
        }
        postInvalidateOnAnimation();
    }

    void setPageNow(int target) {
        page = Math.max(0, Math.min(Math.max(0, getChildCount() - 1), target));
        scroller.forceFinished(true);
        scrollTo(page * getWidth(), 0);
        if (listener != null) listener.onPage(page, getChildCount());
    }

    @Override
    public void computeScroll() {
        if (scroller.computeScrollOffset()) {
            scrollTo(scroller.getCurrX(), 0);
            postInvalidateOnAnimation();
        }
    }

    private void track(MotionEvent e) {
        if (velocity == null) velocity = VelocityTracker.obtain();
        velocity.addMovement(e);
    }

    private void release() {
        removeCallbacks(longPress);
        dragging = false;
        if (velocity != null) { velocity.recycle(); velocity = null; }
    }

    /** Each page: its icons in a grid of equal cells. */
    static final class Grid extends ViewGroup {
        final int columns, rows;
        /** Fixed cell height, for a grid that grows with its items (search, in a ScrollView); 0: fill. */
        int cellHeight;

        Grid(Context c, int columns, int rows) {
            super(c);
            this.columns = columns;
            this.rows = rows;
            setClipChildren(false);
        }

        @Override
        protected void onMeasure(int w, int h) {
            int width = MeasureSpec.getSize(w), height = MeasureSpec.getSize(h);
            int cw = (width - getPaddingLeft() - getPaddingRight()) / columns;
            int ch;
            if (cellHeight > 0) {
                ch = cellHeight;
                height = getPaddingTop() + getPaddingBottom()
                        + ((getChildCount() + columns - 1) / columns) * cellHeight;
            } else {
                ch = (height - getPaddingTop() - getPaddingBottom()) / Math.max(1, rows);
            }
            for (int i = 0; i < getChildCount(); i++)
                getChildAt(i).measure(MeasureSpec.makeMeasureSpec(cw, MeasureSpec.EXACTLY),
                        MeasureSpec.makeMeasureSpec(ch, MeasureSpec.EXACTLY));
            setMeasuredDimension(width, height);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            int cw = (r - l - getPaddingLeft() - getPaddingRight()) / columns;
            int ch = cellHeight > 0 ? cellHeight
                    : (b - t - getPaddingTop() - getPaddingBottom()) / Math.max(1, rows);
            for (int i = 0; i < getChildCount(); i++) {
                View v = getChildAt(i);
                int x = getPaddingLeft() + (i % columns) * cw, y = getPaddingTop() + (i / columns) * ch;
                v.layout(x, y, x + cw, y + ch);
            }
        }
    }
}
