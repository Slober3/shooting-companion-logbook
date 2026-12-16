package org.scorelog.manual;

import static org.scorelog.manual.TargetGeometry.*;
import static org.scorelog.manual.Ui.*;

import android.content.Context;
import android.graphics.*;
import android.view.View;
import java.util.*;

/**
 * Auto-scaled 2D cluster plot centered around (0, 0) displaying all points, detected outliers,
 * centroid offset vector, mean radius circles (inclusive and exclusive of outliers), and the
 * extreme spread chord.
 */
final class ClusterPlotView extends View {
  private static final int PAPER = 0xfffbf7e9;
  private static final int CENTROID_ALL = 0xff16589e;
  private static final int CENTROID_CORE = 0xff006758;
  private static final int OUTLIER_RED = 0xffc64320;
  private static final int AXIS_GRAY = 0xffb8c5bf;

  private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Paint dash = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Paint text = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final float density;
  private final ClusterAnalyzer.ClusterReport report;
  private final Profile profile;

  ClusterPlotView(Context context, ClusterAnalyzer.ClusterReport report, Profile profile) {
    super(context);
    this.density = context.getResources().getDisplayMetrics().density;
    this.report = report;
    this.profile = profile;
    dash.setStyle(Paint.Style.STROKE);
    dash.setPathEffect(new DashPathEffect(new float[] {5 * density, 4 * density}, 0));
    text.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
    setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
    setContentDescription(
        "2D-clusterdiagram van "
            + report.inclusive.pointCount
            + " punten, zwaartepunt "
            + report.inclusive.centroidSummary());
  }

  @Override
  protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
    int width = MeasureSpec.getSize(widthMeasureSpec);
    int desiredH = Math.min(Math.round(230f * density), Math.max(Math.round(180f * density), Math.round(width * 0.68f)));
    setMeasuredDimension(width, resolveSize(desiredH, heightMeasureSpec));
  }

  @Override
  protected void onDraw(Canvas canvas) {
    super.onDraw(canvas);
    int w = getWidth();
    int h = getHeight();
    if (w <= 0 || h <= 0) return;

    float footerH = 22f * density;
    float plotH = Math.max(1f, h - footerH);
    float pad = 18f * density;
    float cx = w * 0.5f;
    float cy = plotH * 0.5f;

    // Background rounded card
    RectF bgRect = new RectF(0, 0, w, h);
    paint.setStyle(Paint.Style.FILL);
    paint.setColor(PAPER);
    canvas.drawRoundRect(bgRect, 12f * density, 12f * density, paint);

    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(1f * density);
    paint.setColor(LINE);
    canvas.drawRoundRect(bgRect, 12f * density, 12f * density, paint);

    if (report.points.isEmpty()) return;

    // Determine symmetric viewing radius around (0, 0) that encompasses all points + mean radius
    double maxExtentMm = profile.isBr50() ? 4.0 : 25.0;
    double halfPoint = report.pointDiameterMm * 0.5;
    for (DataPoint p : report.points) {
      maxExtentMm = Math.max(maxExtentMm, Math.abs(p.xDouble()) + halfPoint);
      maxExtentMm = Math.max(maxExtentMm, Math.abs(p.yDouble()) + halfPoint);
    }
    ClusterAnalyzer.ClusterStats inc = report.inclusive;
    maxExtentMm =
        Math.max(
            maxExtentMm,
            Math.max(Math.abs(inc.centroidXMm), Math.abs(inc.centroidYMm)) + inc.meanRadiusMm);
    maxExtentMm *= 1.18;

    float availRadius = Math.max(10f, Math.min(w * 0.5f - pad, plotH * 0.5f - pad));
    float scale = (float) (availRadius / maxExtentMm);

    // Draw reference concentric rings from the profile that fit in the viewport
    text.setTextSize(9.5f * density);
    text.setTextAlign(Paint.Align.LEFT);
    for (Ring ring : profile.rings) {
      float rPx = ring.radiusMm.floatValue() * scale;
      if (rPx >= 8f * density && rPx <= availRadius * 1.15f) {
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(0.9f * density);
        paint.setColor(0xffd2dcd7);
        canvas.drawCircle(cx, cy, rPx, paint);
      }
    }

    // Nice metric reference circle
    double refRingMm = niceStep(maxExtentMm * 0.55);
    float refPx = (float) (refRingMm * scale);
    if (refPx >= 14f * density && refPx <= availRadius) {
      dash.setColor(0xffb2c2bc);
      dash.setStrokeWidth(1f * density);
      canvas.drawCircle(cx, cy, refPx, dash);
      text.setColor(SUB);
      canvas.drawText(
          "R=" + formatFixed(refRingMm, refRingMm < 2 ? 1 : 0) + " mm",
          cx + 4f * density,
          cy - refPx + 10f * density,
          text);
    }

    // Origin (0, 0) axes
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(1f * density);
    paint.setColor(AXIS_GRAY);
    canvas.drawLine(pad * 0.5f, cy, w - pad * 0.5f, cy, paint);
    canvas.drawLine(cx, pad * 0.5f, cx, plotH - pad * 0.5f, paint);

    // Axis labels
    text.setColor(SUB);
    text.setTextSize(9.5f * density);
    text.setTextAlign(Paint.Align.CENTER);
    canvas.drawText("+Y boven", cx, 11f * density, text);
    text.setTextAlign(Paint.Align.RIGHT);
    canvas.drawText("+X", w - 6f * density, cy - 3f * density, text);

    // Mean Radius circle (inclusive)
    if (inc.hasSpread()) {
      float icx = cx + (float) (inc.centroidXMm * scale);
      float icy = cy - (float) (inc.centroidYMm * scale);
      dash.setColor(report.hasOutliers() ? 0x9916589e : 0xbb006758);
      dash.setStrokeWidth(1.4f * density);
      canvas.drawCircle(icx, icy, (float) (inc.meanRadiusMm * scale), dash);

      // Extreme Spread chord (inclusive)
      if (inc.farthestIndexA >= 0 && inc.farthestIndexB >= 0) {
        DataPoint a = report.points.get(inc.farthestIndexA);
        DataPoint b = report.points.get(inc.farthestIndexB);
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(1.5f * density);
        paint.setColor(report.hasOutliers() ? 0x88c64320 : 0x99006758);
        canvas.drawLine(
            cx + (float) (a.xDouble() * scale),
            cy - (float) (a.yDouble() * scale),
            cx + (float) (b.xDouble() * scale),
            cy - (float) (b.yDouble() * scale),
            paint);
      }
    }

    // Core cluster Mean Radius circle (exclusive of outliers) when outliers exist
    if (report.hasOutliers() && report.exclusive.hasSpread()) {
      ClusterAnalyzer.ClusterStats ex = report.exclusive;
      float ecx = cx + (float) (ex.centroidXMm * scale);
      float ecy = cy - (float) (ex.centroidYMm * scale);
      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(1.8f * density);
      paint.setColor(CENTROID_CORE);
      canvas.drawCircle(ecx, ecy, (float) (ex.meanRadiusMm * scale), paint);
    }

    // Data points
    float dotR = Math.max(3.5f * density, Math.min(12f * density, (float) (halfPoint * scale)));
    for (DataPoint p : report.points) {
      float px = cx + (float) (p.xDouble() * scale);
      float py = cy - (float) (p.yDouble() * scale);
      boolean outlier = report.outlierIds.contains(p.id);

      if (outlier) {
        dash.setColor(OUTLIER_RED);
        dash.setStrokeWidth(1.6f * density);
        canvas.drawCircle(px, py, dotR + 4f * density, dash);
      }

      paint.setStyle(Paint.Style.FILL);
      paint.setColor(outlier ? 0x44c64320 : 0x4d006758);
      canvas.drawCircle(px, py, dotR, paint);

      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(1.5f * density);
      paint.setColor(outlier ? OUTLIER_RED : TEAL);
      canvas.drawCircle(px, py, dotR, paint);

      paint.setStyle(Paint.Style.FILL);
      canvas.drawCircle(px, py, 2f * density, paint);
    }

    // Centroid vector & crosshair (inclusive)
    float icx = cx + (float) (inc.centroidXMm * scale);
    float icy = cy - (float) (inc.centroidYMm * scale);
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(2f * density);
    paint.setColor(CENTROID_ALL);
    canvas.drawLine(cx, cy, icx, icy, paint);
    drawCross(canvas, icx, icy, 5.5f * density, CENTROID_ALL);

    // Core centroid crosshair (exclusive) when outliers exist
    if (report.hasOutliers()) {
      float ecx = cx + (float) (report.exclusive.centroidXMm * scale);
      float ecy = cy - (float) (report.exclusive.centroidYMm * scale);
      drawCross(canvas, ecx, ecy, 5f * density, CENTROID_CORE);
    }

    // Origin dot
    paint.setStyle(Paint.Style.FILL);
    paint.setColor(INK);
    canvas.drawCircle(cx, cy, 2.5f * density, paint);

    // Legend bar at bottom
    float legY = h - 7f * density;
    text.setTextSize(10f * density);
    text.setTextAlign(Paint.Align.CENTER);
    text.setColor(SUB);
    String legend =
        report.hasOutliers()
            ? "• (0,0)   + Zwaartepunt (incl./excl.)   ○ Gem. straal   ◎ Uitschieter"
            : "• (0,0)   + Zwaartepunt   ○ Gem. straal   — Extreme Spread";
    canvas.drawText(legend, w * 0.5f, legY, text);
  }

  private void drawCross(Canvas canvas, float x, float y, float r, int color) {
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(2f * density);
    paint.setColor(color);
    canvas.drawLine(x - r, y, x + r, y, paint);
    canvas.drawLine(x, y - r, x, y + r, paint);
  }

  private static double niceStep(double raw) {
    if (raw <= 1) return 1;
    if (raw <= 2) return 2;
    if (raw <= 5) return 5;
    if (raw <= 10) return 10;
    if (raw <= 25) return 25;
    if (raw <= 50) return 50;
    if (raw <= 100) return 100;
    return 150;
  }
}
