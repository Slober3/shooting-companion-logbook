package org.scorelog.klassiek;

import static org.scorelog.klassiek.Ui.*;

import android.content.Context;
import android.graphics.*;
import android.view.View;

/** Decorative stationery. These drawings have no input, data or scoring behavior. */
final class Paper extends View {
  enum Kind {
    STACK,
    SINGLE,
    FIELDS
  }

  private final Kind kind;
  private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

  Paper(Context context, Kind kind) {
    super(context);
    this.kind = kind;
    setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
    p.setStrokeCap(Paint.Cap.ROUND);
    p.setStrokeJoin(Paint.Join.ROUND);
  }

  private void fill(int color) {
    p.setStyle(Paint.Style.FILL);
    p.setColor(color);
  }

  private void stroke(int color, float width) {
    p.setStyle(Paint.Style.STROKE);
    p.setColor(color);
    p.setStrokeWidth(width);
  }

  private void page(Canvas c, float x, float y, float w, float h, int bg, int edge, float width) {
    fill(bg);
    c.drawRoundRect(x, y, x + w, y + h, 4, 4, p);
    stroke(edge, width);
    c.drawRoundRect(x, y, x + w, y + h, 4, 4, p);
  }

  private void tick(Canvas c, float x, float y, float length, int color) {
    stroke(color, length * .14f);
    Path path = new Path();
    path.moveTo(x - length / 2, y);
    path.lineTo(x - length / 7, y + length / 3);
    path.lineTo(x + length / 2, y - length / 3);
    c.drawPath(path, p);
  }

  @Override
  protected void onDraw(Canvas c) {
    super.onDraw(c);
    float side = kind == Kind.STACK ? 112f : 72f;
    c.save();
    c.scale(getWidth() / side, getHeight() / side);
    if (kind == Kind.STACK) {
      fill(0xffe1eee8);
      c.drawCircle(56, 56, 56, p);
      fill(0xffc9ded6);
      c.drawOval(0, 99, 109, 104, p);
      c.save();
      c.rotate(11, 65, 55);
      page(c, 31, 13, 68, 83, 0xffa6cabf, 0xff579a8a, 1);
      c.restore();
      c.save();
      c.rotate(-9, 50, 58);
      page(c, 15, 14, 70, 87, 0xfffefdf8, INK, 1.3f);
      fill(TEAL);
      c.drawRoundRect(24, 24, 54, 28, 2, 2, p);
      fill(0xffec7746);
      c.drawRoundRect(68, 24, 76, 28, 2, 2, p);
      for (int i = 0; i < 3; i++) {
        float y = 41 + 14 * i;
        fill(0xffd8eee5);
        c.drawRoundRect(24, y - 5, 34, y + 5, 2, 2, p);
        tick(c, 29, y, 6, TEAL);
        stroke(0xff49796e, 1.4f);
        c.drawLine(40, y, 72 - i * 4, y, p);
      }
      stroke(0xff719e92, 1.1f);
      c.drawLine(26, 87, 58, 87, p);
      c.drawLine(26, 91, 46, 91, p);
      c.restore();
      fill(TEAL);
      c.drawCircle(88, 84, 14.5f, p);
      tick(c, 88, 84, 13, WHITE);
    } else {
      boolean single = kind == Kind.SINGLE;
      fill(single ? 0xffe0f1e9 : 0xffe7eff5);
      c.drawRoundRect(0, 0, 72, 72, 13, 13, p);
      c.rotate(-6, 36, 36);
      if (single) {
        page(c, 8.5f, 8.5f, 55, 55, 0xfffffdf4, 0xff527c74, .85f);
        fill(0xff1e2929);
        c.drawCircle(36, 35, 15, p);
        tick(c, 36, 35, 14, 0xfffffdf4);
      } else {
        fill(0xffafc7dc);
        c.drawRoundRect(12, 13, 64, 64, 5, 5, p);
        page(c, 9, 16, 54, 40, 0xfffffdf4, 0xff527c74, .7f);
        fill(0xffdcebe6);
        c.drawRoundRect(13, 20, 19, 52, 1, 1, p);
        c.drawRoundRect(53, 20, 59, 52, 1, 1, p);
        stroke(INK, .75f);
        for (int row = 0; row < 5; row++)
          for (int col = 0; col < 5; col++) {
            int x = 21 + col * 6, y = 22 + row * 6;
            c.drawRoundRect(x, y, x + 3.8f, y + 3.8f, 1, 1, p);
          }
      }
    }
    c.restore();
  }
}
