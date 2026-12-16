package org.scorelog.manual;

import static org.scorelog.manual.Ui.*;

import android.graphics.*;
import android.view.View;
import java.math.BigDecimal;
import java.time.format.DateTimeFormatter;
import java.util.List;

/**
 * Each horizontal slot denotes one recorded session, in date order. The scale always starts at 0.
 */
final class ScoreChart extends View {
  private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final List<Journal.Item> rows;
  private final String focus;
  private final BigDecimal max;
  private final Ui ui;

  ScoreChart(MainActivity a, Journal.Series series) {
    super(a);
    rows = series.rows;
    focus = series.anchor.id;
    max = new BigDecimal(series.anchor.result.maximum);
    ui = a.ui;
    setContentDescription(
        "Grafiek van "
            + MainActivity.number(rows.size(), "sessie", "sessies")
            + ", oudste eerst. Schaal van 0 tot "
            + Journal.decimal(max)
            + ". Alle datums en scores staan in de lijst.");
    setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
  }

  @Override
  protected void onDraw(Canvas canvas) {
    super.onDraw(canvas);
    int h = getHeight(), w = getWidth();
    p.setTextSize(
        android.util.TypedValue.applyDimension(
            android.util.TypedValue.COMPLEX_UNIT_SP, 12, getResources().getDisplayMetrics()));
    float text = p.getTextSize();
    float top = ui.dp(10), bottom = h - ui.dp(14) - text;
    String peak = Journal.decimal(max);
    String middle = Journal.decimal(max.divide(BigDecimal.valueOf(2)));
    float left = Math.max(p.measureText(peak), p.measureText(middle)) + ui.dp(12);
    float right = w - ui.dp(10);
    if (right <= left + ui.dp(12) || bottom <= top) return;
    float mid = (top + bottom) / 2;
    rule(canvas, top, peak, left, right);
    rule(canvas, mid, middle, left, right);
    rule(canvas, bottom, "0", left, right);
    int n = rows.size();
    float step = (right - left) / Math.max(1, n - 1);
    float r = n == 1 ? ui.dp(5) : Math.max(ui.dp(2), Math.min(ui.dp(4), step * .32f));
    float chosenX = -1, chosenY = -1;
    Path path = new Path();
    for (int i = 0; i < n; i++) {
      Journal.Item item = rows.get(i);
      float x = n == 1 ? (left + right) / 2 : left + i * step;
      float y = bottom - (float) (item.value.doubleValue() / max.doubleValue()) * (bottom - top);
      if (i == 0) path.moveTo(x, y);
      else path.lineTo(x, y);
      if (item.id.equals(focus)) {
        chosenX = x;
        chosenY = y;
      }
    }
    p.setColor(TEAL);
    p.setStyle(Paint.Style.STROKE);
    p.setStrokeWidth(ui.dp(2));
    p.setStrokeJoin(Paint.Join.ROUND);
    canvas.drawPath(path, p);
    p.setStyle(Paint.Style.FILL);
    for (int i = 0; i < n; i++) {
      float x = n == 1 ? (left + right) / 2 : left + i * step;
      float y =
          bottom - (float) (rows.get(i).value.doubleValue() / max.doubleValue()) * (bottom - top);
      canvas.drawCircle(x, y, r, p);
    }
    if (chosenX >= 0) {
      p.setColor(WHITE);
      canvas.drawCircle(chosenX, chosenY, r + ui.dp(3), p);
      p.setStyle(Paint.Style.STROKE);
      p.setStrokeWidth(ui.dp(2));
      p.setColor(TEAL);
      canvas.drawCircle(chosenX, chosenY, r + ui.dp(3), p);
      p.setStyle(Paint.Style.FILL);
      canvas.drawCircle(chosenX, chosenY, r, p);
    }
    p.setColor(SUB);
    String format = rows.get(0).day.getYear() == rows.get(n - 1).day.getYear() ? "d MMM" : "d/M/yy";
    DateTimeFormatter stamp = DateTimeFormatter.ofPattern(format, NL);
    String first = rows.get(0).day.format(stamp), last = rows.get(n - 1).day.format(stamp);
    if (first.equals(last)) {
      p.setTextAlign(Paint.Align.CENTER);
      canvas.drawText(first, (left + right) / 2, h - ui.dp(2), p);
    } else {
      p.setTextAlign(Paint.Align.LEFT);
      canvas.drawText(first, left - ui.dp(6), h - ui.dp(2), p);
      p.setTextAlign(Paint.Align.RIGHT);
      canvas.drawText(last, w, h - ui.dp(2), p);
    }
  }

  private void rule(Canvas canvas, float y, String label, float left, float right) {
    p.setColor(0xffc8d5ce);
    p.setStrokeWidth(Math.max(1f, ui.density));
    canvas.drawLine(left, y, right, y, p);
    p.setColor(SUB);
    p.setTextAlign(Paint.Align.RIGHT);
    canvas.drawText(label, left - ui.dp(12), y - (p.descent() + p.ascent()) / 2, p);
  }
}
