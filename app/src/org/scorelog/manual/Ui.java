package org.scorelog.manual;

import android.app.Activity;
import android.content.res.ColorStateList;
import android.graphics.*;
import android.graphics.drawable.*;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.*;
import android.widget.*;
import java.util.Locale;

final class Ui {
  static final int BG = 0xfffaf9f5,
      INK = 0xff152f2d,
      SUB = 0xff526865,
      TEAL = 0xff006758,
      PALE = 0xffdcf2e9,
      LINE = 0xffdde4de,
      WHITE = 0xffffffff,
      FAINT = 0xffefefea,
      WARN = 0xff8a480d,
      CREAM = 0xffffedcf,
      RED = 0xffa53824,
      DARK = 0xff172e2e;
  static final int FILL = -1, WRAP = -2;
  static final Locale NL = new Locale("nl", "BE");
  static final String BACK = "back",
      PLUS = "plus",
      NEXT = "next",
      HISTORY = "history",
      CHECK = "check",
      UNDO = "undo",
      MORE = "more",
      LOCK = "lock",
      PEN = "pen",
      BIN = "bin",
      CLOSE = "close",
      MINUS = "minus",
      DOWN = "down",
      HOME = "home",
      HELP = "help";
  final Activity a;
  final float density;

  Ui(Activity a) {
    this.a = a;
    density = a.getResources().getDisplayMetrics().density;
  }

  int dp(int x) {
    return x <= 0 ? x : Math.round(x * density);
  }

  boolean compact() {
    return a.getResources().getConfiguration().screenWidthDp < 360;
  }

  boolean landscape() {
    return a.getResources().getConfiguration().orientation == 2;
  }

  LinearLayout row() {
    return box(LinearLayout.HORIZONTAL);
  }

  LinearLayout col() {
    return box(LinearLayout.VERTICAL);
  }

  private LinearLayout box(int direction) {
    LinearLayout l = new LinearLayout(a);
    l.setOrientation(direction);
    l.setGravity(Gravity.CENTER_VERTICAL);
    l.setBaselineAligned(false);
    return l;
  }

  <V extends View> V add(LinearLayout p, V v, int w, int h) {
    return add(p, v, w, h, 0);
  }

  <V extends View> V add(LinearLayout p, V v, int w, int h, float weight) {
    p.addView(v, new LinearLayout.LayoutParams(dp(w), dp(h), weight));
    return v;
  }

  <V extends View> V line(LinearLayout p, V v) {
    return add(p, v, FILL, WRAP);
  }

  <V extends View> V flex(LinearLayout p, V v) {
    return p.getOrientation() == LinearLayout.VERTICAL
        ? add(p, v, FILL, 0, 1)
        : add(p, v, 0, WRAP, 1);
  }

  void gap(LinearLayout p, int size) {
    add(p, new Space(a), size, size);
  }

  void pad(View v, int h, int t, int b) {
    v.setPadding(dp(h), dp(t), dp(h), dp(b));
  }

  void divider(LinearLayout p) {
    View v = new View(a);
    v.setBackgroundColor(LINE);
    p.addView(v, new LinearLayout.LayoutParams(FILL, Math.max(1, dp(1))));
  }

  GradientDrawable shape(int fill, int radius, int outline) {
    GradientDrawable d = new GradientDrawable();
    d.setColor(fill);
    d.setCornerRadius(dp(radius));
    if (outline != 0) d.setStroke(Math.max(1, dp(1)), outline);
    return d;
  }

  void card(View v, int color, int radius, int outline) {
    v.setBackground(shape(color, radius, outline));
  }

  void ripple(View v, int color, int radius, int outline) {
    v.setBackground(
        new RippleDrawable(
            ColorStateList.valueOf(color == TEAL ? 0x38ffffff : 0x18005545),
            shape(color, radius, outline),
            shape(WHITE, radius, 0)));
  }

  TextView label(String s, float sp, int color, boolean bold) {
    TextView t = new TextView(a);
    t.setText(s);
    t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
    t.setTextColor(color);
    t.setIncludeFontPadding(false);
    t.setGravity(Gravity.CENTER_VERTICAL);
    t.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
    t.setLineSpacing(dp(2), 1);
    return t;
  }

  TextView centered(String s, float sp, int color, boolean bold) {
    TextView t = label(s, sp, color, bold);
    t.setGravity(Gravity.CENTER);
    return t;
  }

  TextView title(String s) {
    TextView t = label(s, 22, INK, true);
    t.setLetterSpacing(-.025f);
    t.setAccessibilityHeading(true);
    return t;
  }

  TextView tag(String s, int color) {
    TextView t = label(s, 12, color, true);
    t.setLetterSpacing(.085f);
    return t;
  }

  TextView btn(String title, String icon, int bg, int fg, Runnable action) {
    TextView t = centered(title, 15, fg, true);
    t.setMinimumWidth(dp(48));
    pad(t, icon == null ? 12 : 10, 7, 7);
    if (icon != null) {
      t.setCompoundDrawables(glyph(icon, fg, 21), null, null, null);
      t.setCompoundDrawablePadding(dp(7));
    }
    t.setSingleLine(true);
    t.setMinHeight(dp(48));
    t.setEllipsize(TextUtils.TruncateAt.END);
    t.setAccessibilityDelegate(
        new View.AccessibilityDelegate() {
          @Override
          public void onInitializeAccessibilityNodeInfo(
              View v, android.view.accessibility.AccessibilityNodeInfo n) {
            super.onInitializeAccessibilityNodeInfo(v, n);
            n.setClassName(Button.class.getName());
          }
        });
    t.setFocusable(true);
    ripple(t, bg, 14, 0);
    t.setOnClickListener(v -> action.run());
    return t;
  }

  TextView link(String title, Runnable action) {
    return btn(title, null, 0, TEAL, action);
  }

  TextView primary(String title, Runnable action) {
    TextView t = btn(title, null, TEAL, WHITE, action);
    t.setTextSize(17);
    t.setMinHeight(dp(56));
    return t;
  }

  Drawable glyph(String key, int color, int d) {
    Glyph g = new Glyph(key, color);
    g.setBounds(0, 0, dp(d), dp(d));
    return g;
  }

  ImageButton icon(String key, String title, int ink, Runnable action) {
    ImageButton b = new ImageButton(a);
    b.setImageDrawable(glyph(key, ink, 24));
    b.setContentDescription(title);
    b.setFocusable(true);
    b.setScaleType(ImageView.ScaleType.CENTER);
    b.setMinimumHeight(dp(48));
    b.setMinimumWidth(dp(48));
    b.setPadding(0, 0, 0, 0);
    ripple(b, 0, 18, 0);
    b.setOnClickListener(v -> action.run());
    return b;
  }

  LinearLayout bar(LinearLayout parent, String text, Runnable back) {
    LinearLayout l = line(parent, row());
    pad(l, 8, 5, 5);
    if (back != null) add(l, icon(BACK, "Terug", INK, back), 48, 48);
    else gap(l, 12);
    TextView t = flex(l, title(text));
    t.setSingleLine(true);
    t.setEllipsize(TextUtils.TruncateAt.END);
    t.setTextSize(20);
    return l;
  }

  LinearLayout scroll(LinearLayout parent) {
    ScrollView scroll = flex(parent, new ScrollView(a));
    scroll.setFillViewport(true);
    LinearLayout content = col();
    content.setGravity(Gravity.TOP);
    pad(content, 20, 10, 24);
    scroll.addView(content, new ScrollView.LayoutParams(FILL, WRAP));
    return content;
  }

  static final class Glyph extends Drawable {
    final String key;
    final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Glyph(String key, int color) {
      this.key = key;
      p.setColor(color);
      p.setStyle(Paint.Style.STROKE);
      p.setStrokeWidth(1.85f);
      p.setStrokeCap(Paint.Cap.ROUND);
      p.setStrokeJoin(Paint.Join.ROUND);
    }

    void path(Canvas c, float... v) {
      Path q = new Path();
      q.moveTo(v[0], v[1]);
      for (int i = 2; i < v.length; i += 2) q.lineTo(v[i], v[i + 1]);
      c.drawPath(q, p);
    }

    @Override
    public void draw(Canvas c) {
      Rect bounds = getBounds();
      c.save();
      c.translate(bounds.left, bounds.top);
      c.scale(bounds.width() / 24f, bounds.height() / 24f);
      switch (key) {
        case BACK:
          path(c, 11, 5, 4, 12, 11, 19);
          path(c, 5, 12, 20, 12);
          break;
        case PLUS:
          path(c, 5, 12, 19, 12);
          path(c, 12, 5, 12, 19);
          break;
        case MINUS:
          path(c, 5, 12, 19, 12);
          break;
        case CLOSE:
          path(c, 6, 6, 18, 18);
          path(c, 18, 6, 6, 18);
          break;
        case NEXT:
          path(c, 9, 5, 16, 12, 9, 19);
          break;
        case DOWN:
          path(c, 6, 9, 12, 15, 18, 9);
          break;
        case HISTORY:
          c.drawArc(3, 3, 21, 21, 212, 302, false, p);
          path(c, 3, 3, 3, 9, 8.5f, 9);
          path(c, 12, 7, 12, 12, 15.5f, 14);
          break;
        case CHECK:
          path(c, 4, 12, 10, 18, 20, 6);
          break;
        case UNDO:
          path(c, 9, 4, 3, 10, 9, 16);
          path(c, 4, 10, 14, 10);
          c.drawArc(7, 10, 21, 24, -90, 108, false, p);
          break;
        case MORE:
          p.setStyle(Paint.Style.FILL);
          for (int i = 6; i <= 18; i += 6) c.drawCircle(12, i, 1.65f, p);
          break;
        case LOCK:
          c.drawRoundRect(5, 10, 19, 21, 2, 2, p);
          c.drawArc(8, 2, 16, 11, 180, 180, false, p);
          path(c, 8, 6, 8, 10);
          path(c, 16, 6, 16, 10);
          path(c, 12, 14.5f, 12, 16.5f);
          break;
        case PEN:
          path(c, 4, 20, 5, 15, 16, 4, 20, 8, 9, 19, 4, 20);
          path(c, 13, 7, 17, 11);
          break;
        case BIN:
          path(c, 4, 6, 20, 6);
          path(c, 6, 7, 7, 21, 17, 21, 18, 7);
          path(c, 9, 6, 9, 3, 15, 3, 15, 6);
          path(c, 10, 10, 10, 17);
          path(c, 14, 10, 14, 17);
          break;
        case HOME:
          path(c, 3, 11, 12, 3, 21, 11, 21, 21, 15, 21, 15, 14, 9, 14, 9, 21, 3, 21, 3, 11);
          break;
        case HELP:
          c.drawCircle(12, 12, 9, p);
          c.drawArc(9, 7, 15, 13, 180, 265, false, p);
          path(c, 12, 13, 12, 14);
          path(c, 12, 17, 12, 17.1f);
          break;
      }
      c.restore();
    }

    @Override
    public int getIntrinsicWidth() {
      return getBounds().width();
    }

    @Override
    public int getIntrinsicHeight() {
      return getBounds().height();
    }

    @Override
    public void setAlpha(int alpha) {
      p.setAlpha(alpha);
    }

    @Override
    public void setColorFilter(ColorFilter f) {
      p.setColorFilter(f);
    }

    @Override
    public int getOpacity() {
      return PixelFormat.TRANSLUCENT;
    }
  }
}
