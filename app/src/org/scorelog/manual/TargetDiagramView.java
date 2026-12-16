package org.scorelog.manual;

import static org.scorelog.manual.TargetGeometry.*;
import static org.scorelog.manual.Ui.*;

import android.content.Context;
import android.graphics.*;
import android.view.MotionEvent;
import android.view.ScaleGestureDetector;
import android.view.View;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.*;

/**
 * Interactive 2D concentric ring diagram canvas rendered in exact physical millimetres.
 *
 * <p>Coordinate system: origin (0, 0) at diagram center, +X right, +Y up. Displays concentric
 * rings, BR50 50x50 mm scoring border (4-point zone) or ISSF black aiming center, exact-scale
 * point circles matching the fixed point diameter, boundary-touch indicators, and an optional live
 * cluster overlay (centroid, offset vector, mean radius circle, extreme spread line, outliers).
 */
final class TargetDiagramView extends View {
  interface Listener {
    void onAddPoint(BigDecimal xMm, BigDecimal yMm);

    void onMovePoint(String pointId, BigDecimal xMm, BigDecimal yMm);

    void onSelectPoint(String pointId);
  }

  private static final int PAPER = 0xfffbf7e9;
  private static final int BLACK_CENTER = 0xff22312f;
  private static final int RING_DARK = 0xff5a6f6c;
  private static final int RING_LIGHT = 0xc8f4f7f5;
  private static final int POINT_FILL = 0x55006758;
  private static final int POINT_OUTLIER = 0xffc64320;
  private static final int POINT_EDGE = 0xffc47314;
  private static final int POINT_DUP = 0xff7b8e8a;
  private static final int CENTROID_BLUE = 0xff16589e;

  private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Paint dashPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final float density;
  private final ScaleGestureDetector scaleDetector;

  private Profile profile = Profile.ISSF_PRECISION;
  private EdgeMode edgeMode = EdgeMode.INWARD;
  private BigDecimal pointDiameterMm = ISSF_DEFAULT_DIAMETER_MM;
  private int activeBullIndex = 0;
  private List<PointScore> pointScores = Collections.emptyList();
  private ClusterAnalyzer.ClusterReport clusterOverlay;
  private boolean showClusterOverlay = true;
  private boolean panMode = false;
  private String selectedId;
  private Listener listener;

  private float zoom = 1.0f;
  private float panXMm = 0f;
  private float panYMm = 0f;

  // Touch interaction state
  private float downX, downY, lastX, lastY;
  private boolean draggingPoint;
  private boolean panning;
  private boolean movedBeyondSlop;
  private String touchedPointId;
  private BigDecimal dragXMm, dragYMm;
  private final float touchSlop;

  TargetDiagramView(Context context) {
    super(context);
    density = context.getResources().getDisplayMetrics().density;
    touchSlop = 8f * density;
    textPaint.setTextAlign(Paint.Align.CENTER);
    textPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
    dashPaint.setStyle(Paint.Style.STROKE);
    dashPaint.setPathEffect(new DashPathEffect(new float[] {6 * density, 4 * density}, 0));
    scaleDetector =
        new ScaleGestureDetector(
            context,
            new ScaleGestureDetector.SimpleOnScaleGestureListener() {
              @Override
              public boolean onScale(ScaleGestureDetector detector) {
                float factor = detector.getScaleFactor();
                setZoom(zoom * factor);
                return true;
              }
            });
    setFocusable(true);
    setContentDescription("Interactief 2D concentrisch ringdiagram");
  }

  void setListener(Listener listener) {
    this.listener = listener;
  }

  void setData(
      Profile profile,
      EdgeMode edgeMode,
      BigDecimal pointDiameterMm,
      int activeBullIndex,
      List<PointScore> pointScores,
      ClusterAnalyzer.ClusterReport clusterOverlay,
      String selectedId) {
    boolean profileChanged = this.profile != profile || this.activeBullIndex != activeBullIndex;
    this.profile = profile;
    this.edgeMode = edgeMode;
    this.pointDiameterMm = pointDiameterMm;
    this.activeBullIndex = activeBullIndex;
    this.pointScores = pointScores == null ? Collections.emptyList() : pointScores;
    this.clusterOverlay = clusterOverlay;
    this.selectedId = selectedId;
    if (profileChanged) {
      zoom = 1.0f;
      panXMm = 0f;
      panYMm = 0f;
    }
    invalidate();
  }

  void setShowClusterOverlay(boolean show) {
    if (this.showClusterOverlay != show) {
      this.showClusterOverlay = show;
      invalidate();
    }
  }

  void setPanMode(boolean panMode) {
    this.panMode = panMode;
  }

  boolean isPanMode() {
    return panMode;
  }

  float getZoom() {
    return zoom;
  }

  void setZoom(float nextZoom) {
    zoom = Math.max(1.0f, Math.min(10.0f, nextZoom));
    clampPan();
    invalidate();
  }

  void resetView() {
    zoom = 1.0f;
    panXMm = 0f;
    panYMm = 0f;
    invalidate();
  }

  private void clampPan() {
    float maxPanX = profile.halfWidthMm.floatValue() * (1f - 1f / zoom);
    float maxPanY = profile.halfHeightMm.floatValue() * (1f - 1f / zoom);
    panXMm = Math.max(-maxPanX, Math.min(maxPanX, panXMm));
    panYMm = Math.max(-maxPanY, Math.min(maxPanY, panYMm));
  }

  private float basePxPerMm(int w, int h) {
    float margin = 18f * density;
    float availW = Math.max(1f, w - 2f * margin);
    float availH = Math.max(1f, h - 2f * margin);
    return Math.min(
        availW / profile.diagramWidthMm.floatValue(),
        availH / profile.diagramHeightMm.floatValue());
  }

  private float pxPerMm() {
    return basePxPerMm(getWidth(), getHeight()) * zoom;
  }

  private float mmToScreenX(double xMm) {
    return getWidth() * 0.5f + (float) (xMm - panXMm) * pxPerMm();
  }

  private float mmToScreenY(double yMm) {
    // Cartesian +Y goes UP on screen.
    return getHeight() * 0.5f - (float) (yMm - panYMm) * pxPerMm();
  }

  private double screenToMmX(float sx) {
    return panXMm + (sx - getWidth() * 0.5f) / pxPerMm();
  }

  private double screenToMmY(float sy) {
    return panYMm - (sy - getHeight() * 0.5f) / pxPerMm();
  }

  private BigDecimal clampAndRoundMm(double rawMm, BigDecimal halfLimit) {
    double lim = halfLimit.doubleValue();
    double clamped = Math.max(-lim, Math.min(lim, rawMm));
    int decimals = profile.isBr50() ? 2 : 1;
    return normalize(BigDecimal.valueOf(clamped).setScale(decimals, RoundingMode.HALF_UP));
  }

  private String findPointNear(float sx, float sy) {
    float hitRadiusPx = Math.max(20f * density, pointDiameterMm.floatValue() * 0.5f * pxPerMm() + 6f * density);
    float bestDistSq = hitRadiusPx * hitRadiusPx;
    String bestId = null;
    for (int i = pointScores.size() - 1; i >= 0; i--) {
      PointScore ps = pointScores.get(i);
      if (ps.point.miss) continue;
      float px = mmToScreenX(ps.point.xDouble());
      float py = mmToScreenY(ps.point.yDouble());
      float dx = sx - px;
      float dy = sy - py;
      float d2 = dx * dx + dy * dy;
      if (d2 <= bestDistSq) {
        bestDistSq = d2;
        bestId = ps.point.id;
      }
    }
    return bestId;
  }

  @Override
  protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
    int width = MeasureSpec.getSize(widthMeasureSpec);
    int desiredH = Math.min(width, Math.round(340f * density));
    if (desiredH < Math.round(240f * density)) desiredH = Math.round(240f * density);
    int height = resolveSize(desiredH, heightMeasureSpec);
    setMeasuredDimension(width, height);
  }

  @Override
  public boolean onTouchEvent(MotionEvent event) {
    if (getWidth() <= 0 || getHeight() <= 0) return false;
    if (getParent() != null) getParent().requestDisallowInterceptTouchEvent(true);
    scaleDetector.onTouchEvent(event);

    int action = event.getActionMasked();
    if (event.getPointerCount() > 1) {
      draggingPoint = false;
      dragXMm = null;
      dragYMm = null;
      panning = true;
      lastX = event.getX();
      lastY = event.getY();
      invalidate();
      return true;
    }

    switch (action) {
      case MotionEvent.ACTION_DOWN:
        downX = lastX = event.getX();
        downY = lastY = event.getY();
        movedBeyondSlop = false;
        draggingPoint = false;
        panning = panMode;
        dragXMm = null;
        dragYMm = null;
        touchedPointId = panMode ? null : findPointNear(downX, downY);
        if (touchedPointId != null && touchedPointId.equals(selectedId)) {
          draggingPoint = true;
        }
        return true;

      case MotionEvent.ACTION_MOVE:
        if (scaleDetector.isInProgress()) return true;
        float x = event.getX();
        float y = event.getY();
        if (!movedBeyondSlop && Math.hypot(x - downX, y - downY) > touchSlop) {
          movedBeyondSlop = true;
          if (!draggingPoint && touchedPointId != null) {
            draggingPoint = true;
            selectedId = touchedPointId;
            if (listener != null) listener.onSelectPoint(selectedId);
          } else if (!draggingPoint && zoom > 1.01f) {
            panning = true;
          }
        }
        if (draggingPoint && touchedPointId != null) {
          dragXMm = clampAndRoundMm(screenToMmX(x), profile.halfWidthMm);
          dragYMm = clampAndRoundMm(screenToMmY(y), profile.halfHeightMm);
          invalidate();
        } else if (panning) {
          float dxPx = x - lastX;
          float dyPx = y - lastY;
          float scale = pxPerMm();
          if (scale > 0) {
            panXMm -= dxPx / scale;
            panYMm += dyPx / scale;
            clampPan();
            invalidate();
          }
        }
        lastX = x;
        lastY = y;
        return true;

      case MotionEvent.ACTION_UP:
        if (draggingPoint && touchedPointId != null && dragXMm != null && dragYMm != null) {
          if (listener != null) listener.onMovePoint(touchedPointId, dragXMm, dragYMm);
        } else if (!movedBeyondSlop && !panMode) {
          if (touchedPointId != null) {
            selectedId = touchedPointId;
            if (listener != null) listener.onSelectPoint(touchedPointId);
            invalidate();
          } else if (listener != null) {
            BigDecimal newX = clampAndRoundMm(screenToMmX(event.getX()), profile.halfWidthMm);
            BigDecimal newY = clampAndRoundMm(screenToMmY(event.getY()), profile.halfHeightMm);
            listener.onAddPoint(newX, newY);
          }
        }
        draggingPoint = false;
        panning = false;
        touchedPointId = null;
        dragXMm = null;
        dragYMm = null;
        invalidate();
        return true;

      case MotionEvent.ACTION_CANCEL:
        draggingPoint = false;
        panning = false;
        touchedPointId = null;
        dragXMm = null;
        dragYMm = null;
        invalidate();
        return true;

      default:
        return true;
    }
  }

  @Override
  protected void onDraw(Canvas canvas) {
    super.onDraw(canvas);
    int w = getWidth();
    int h = getHeight();
    if (w <= 0 || h <= 0) return;

    float scale = pxPerMm();
    float cx = mmToScreenX(0);
    float cy = mmToScreenY(0);

    // Background frame
    canvas.drawColor(0xffe8ede9);

    // Physical card / sub-diagram square
    float left = mmToScreenX(-profile.halfWidthMm.doubleValue());
    float right = mmToScreenX(profile.halfWidthMm.doubleValue());
    float top = mmToScreenY(profile.halfHeightMm.doubleValue());
    float bottom = mmToScreenY(-profile.halfHeightMm.doubleValue());

    paint.setStyle(Paint.Style.FILL);
    paint.setColor(PAPER);
    canvas.drawRect(left, top, right, bottom, paint);

    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(Math.max(1.5f, 1.5f * density));
    paint.setColor(profile.isBr50() ? TEAL : 0xff9fb0aa);
    canvas.drawRect(left, top, right, bottom, paint);

    // Clip target internals to view bounds
    canvas.save();
    canvas.clipRect(0, 0, w, h);

    // Dark aiming center for ISSF targets
    float blackRadiusPx = 0;
    if (profile.blackDiameterMm != null) {
      blackRadiusPx = profile.blackDiameterMm.floatValue() * 0.5f * scale;
      paint.setStyle(Paint.Style.FILL);
      paint.setColor(BLACK_CENTER);
      canvas.drawCircle(cx, cy, blackRadiusPx, paint);
    }

    // Concentric rings
    textPaint.setTextSize(Math.max(9f * density, Math.min(13f * density, 10.5f * density)));
    for (int i = profile.rings.size() - 1; i >= 0; i--) {
      Ring ring = profile.rings.get(i);
      float rPx = ring.radiusMm.floatValue() * scale;
      boolean insideBlack = profile.blackDiameterMm != null && rPx <= blackRadiusPx + 0.5f;
      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(Math.max(1f, (ring.value == 10 ? 1.4f : 1.0f) * density));
      paint.setColor(insideBlack ? RING_LIGHT : RING_DARK);
      canvas.drawCircle(cx, cy, rPx, paint);

      // Ring value labels on right & left when enough visual room
      if (ring.value < profile.maxRingValue) {
        float prevRadiusMm = i > 0 ? profile.rings.get(i - 1).radiusMm.floatValue() : 0f;
        float bandWidthPx = (ring.radiusMm.floatValue() - prevRadiusMm) * scale;
        if (bandWidthPx >= 11f * density) {
          float labelR = (ring.radiusMm.floatValue() + prevRadiusMm) * 0.5f * scale;
          textPaint.setColor(insideBlack ? RING_LIGHT : RING_DARK);
          float baseline = cy - (textPaint.ascent() + textPaint.descent()) * 0.5f;
          canvas.drawText(String.valueOf(ring.value), cx + labelR, baseline, textPaint);
          canvas.drawText(String.valueOf(ring.value), cx - labelR, baseline, textPaint);
        }
      }
    }

    // BR50 4-point zone indicator in corner of the 50x50 mm square
    if (profile.isBr50()) {
      textPaint.setColor(SUB);
      textPaint.setTextSize(10.5f * density);
      textPaint.setTextAlign(Paint.Align.LEFT);
      canvas.drawText("Vak " + (activeBullIndex + 1), left + 6 * density, top + 14 * density, textPaint);
      textPaint.setTextAlign(Paint.Align.RIGHT);
      canvas.drawText("4-pt zone", right - 6 * density, top + 14 * density, textPaint);
      textPaint.setTextAlign(Paint.Align.CENTER);
    }

    // Inner-ten (X) circle or dot
    if (profile.innerTenRadiusMm != null) {
      float xrPx = profile.innerTenRadiusMm.floatValue() * scale;
      if (profile.isBr50()) {
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(INK);
        canvas.drawCircle(cx, cy, Math.max(1.8f * density, xrPx), paint);
      } else {
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(Math.max(1f, 0.9f * density));
        paint.setColor(RING_LIGHT);
        canvas.drawCircle(cx, cy, xrPx, paint);
      }
    }

    // Origin (0, 0) crosshairs
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(Math.max(1f, 0.8f * density));
    paint.setColor(profile.blackDiameterMm != null ? 0x55ffffff : 0x55006758);
    float crossPx = 10f * density;
    canvas.drawLine(cx - crossPx, cy, cx + crossPx, cy, paint);
    canvas.drawLine(cx, cy - crossPx, cx, cy + crossPx, paint);

    // Optional live cluster overlay (Extreme Spread line, Mean Radius circle, Centroid)
    Set<String> outlierIds =
        clusterOverlay != null ? clusterOverlay.outlierIds : Collections.emptySet();
    if (showClusterOverlay && clusterOverlay != null && clusterOverlay.inclusive.pointCount >= 2) {
      ClusterAnalyzer.ClusterStats st = clusterOverlay.inclusive;
      float ccx = mmToScreenX(st.centroidXMm);
      float ccy = mmToScreenY(st.centroidYMm);

      // Mean Radius circle around centroid
      dashPaint.setColor(0x9916589e);
      dashPaint.setStrokeWidth(1.3f * density);
      canvas.drawCircle(ccx, ccy, (float) (st.meanRadiusMm * scale), dashPaint);

      // Extreme Spread line between farthest pair
      if (st.farthestIndexA >= 0 && st.farthestIndexB >= 0) {
        DataPoint a = clusterOverlay.points.get(st.farthestIndexA);
        DataPoint b = clusterOverlay.points.get(st.farthestIndexB);
        dashPaint.setColor(0xaa006758);
        dashPaint.setStrokeWidth(1.5f * density);
        canvas.drawLine(
            mmToScreenX(a.xDouble()),
            mmToScreenY(a.yDouble()),
            mmToScreenX(b.xDouble()),
            mmToScreenY(b.yDouble()),
            dashPaint);
      }

      // Offset vector from (0, 0) to centroid
      paint.setStyle(Paint.Style.STROKE);
      paint.setColor(CENTROID_BLUE);
      paint.setStrokeWidth(1.8f * density);
      canvas.drawLine(cx, cy, ccx, ccy, paint);

      // Centroid crosshair
      float cr = 5.5f * density;
      canvas.drawLine(ccx - cr, ccy, ccx + cr, ccy, paint);
      canvas.drawLine(ccx, ccy - cr, ccx, ccy + cr, paint);
      paint.setStyle(Paint.Style.FILL);
      canvas.drawCircle(ccx, ccy, 2.2f * density, paint);
    }

    // Plot all non-miss points at exact physical projectile diameter scale
    float pointRadiusPx = Math.max(3.5f * density, pointDiameterMm.floatValue() * 0.5f * scale);
    for (int i = 0; i < pointScores.size(); i++) {
      PointScore ps = pointScores.get(i);
      if (ps.point.miss) continue;
      boolean isSelected = ps.point.id.equals(selectedId);
      boolean isBeingDragged = draggingPoint && ps.point.id.equals(touchedPointId) && dragXMm != null;
      double pxMm = isBeingDragged ? dragXMm.doubleValue() : ps.point.xDouble();
      double pyMm = isBeingDragged ? dragYMm.doubleValue() : ps.point.yDouble();
      float sx = mmToScreenX(pxMm);
      float sy = mmToScreenY(pyMm);
      boolean isOutlier = outlierIds.contains(ps.point.id);

      int strokeColor =
          isOutlier
              ? POINT_OUTLIER
              : ps.duplicateIgnored
                  ? POINT_DUP
                  : ps.edgeAffected ? POINT_EDGE : TEAL;

      if (isSelected) {
        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(2.6f * density);
        paint.setColor(WHITE);
        canvas.drawCircle(sx, sy, pointRadiusPx + 3.5f * density, paint);
        paint.setStrokeWidth(1.6f * density);
        paint.setColor(strokeColor);
        canvas.drawCircle(sx, sy, pointRadiusPx + 3.5f * density, paint);
      }

      paint.setStyle(Paint.Style.FILL);
      paint.setColor(
          isOutlier
              ? 0x44c64320
              : ps.duplicateIgnored ? 0x337b8e8a : ps.edgeAffected ? 0x44c47314 : POINT_FILL);
      canvas.drawCircle(sx, sy, pointRadiusPx, paint);

      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(Math.max(1.4f * density, 1.8f * density));
      paint.setColor(strokeColor);
      canvas.drawCircle(sx, sy, pointRadiusPx, paint);

      // Center dot
      paint.setStyle(Paint.Style.FILL);
      paint.setColor(strokeColor);
      canvas.drawCircle(sx, sy, Math.max(1.8f * density, 2.2f * density), paint);
    }

    canvas.restore();

    // Live drag HUD badge in top-center while dragging
    if (draggingPoint && dragXMm != null && dragYMm != null) {
      DataPoint preview = new DataPoint("preview", activeBullIndex, dragXMm, dragYMm, false);
      PointScore eval = evaluatePoint(profile, edgeMode, pointDiameterMm, preview);
      String hud =
          "("
              + formatExact(dragXMm)
              + "; "
              + formatExact(dragYMm)
              + ") mm · d="
              + formatFixed(eval.distanceMm, 2)
              + " · "
              + eval.shortScore()
              + (eval.edgeAffected ? " · rand" : "");
      drawPill(canvas, w * 0.5f, 18f * density, hud, DARK, WHITE);
    }

    // Bottom status pill: diameter, zoom, edge mode
    String footer =
        "Ø "
            + formatExact(pointDiameterMm)
            + " mm · "
            + edgeMode.label
            + " · "
            + formatFixed(zoom, 1)
            + "×";
    drawPill(canvas, w * 0.5f, h - 14f * density, footer, 0xd9ffffff, INK);
  }

  private void drawPill(Canvas canvas, float cx, float cy, String label, int bg, int fg) {
    textPaint.setTextSize(11f * density);
    textPaint.setTextAlign(Paint.Align.CENTER);
    float tw = textPaint.measureText(label);
    float ph = 20f * density;
    float pw = tw + 16f * density;
    RectF rect = new RectF(cx - pw * 0.5f, cy - ph * 0.5f, cx + pw * 0.5f, cy + ph * 0.5f);
    paint.setStyle(Paint.Style.FILL);
    paint.setColor(bg);
    canvas.drawRoundRect(rect, ph * 0.5f, ph * 0.5f, paint);
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(1f * density);
    paint.setColor(LINE);
    canvas.drawRoundRect(rect, ph * 0.5f, ph * 0.5f, paint);
    textPaint.setColor(fg);
    float baseline = cy - (textPaint.ascent() + textPaint.descent()) * 0.5f;
    canvas.drawText(label, cx, baseline, textPaint);
  }
}
