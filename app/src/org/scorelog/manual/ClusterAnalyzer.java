package org.scorelog.manual;

import static org.scorelog.manual.TargetGeometry.*;

import java.util.*;

/**
 * Statistical 2D cluster analysis computed directly from manually entered (x, y) coordinates.
 *
 * <p>Calculates Extreme Spread (center-to-center and edge-to-edge including point diameter), Mean
 * Radius, horizontal (X) and vertical (Y) variance and standard deviation, Centroid relative to (0,
 * 0), robust 2D outlier detection (with full inclusive vs. exclusive statistics), per-sub-diagram
 * and sheet-wide BR50 aggregation, and actionable pattern diagnostics.
 */
final class ClusterAnalyzer {
  private static final double MAD_SCALE = 1.4826;
  private static final double OUTLIER_Z_THRESHOLD = 3.0;
  private static final double MIN_EFFECTIVE_SIGMA_MM = 0.25;
  private static final double ZERO_MAD_MIN_RADIUS_MM = 1.0;

  enum Severity {
    OK,
    INFO,
    ATTENTION
  }

  /** Actionable pattern or diagnostic finding shown in the UI. */
  static final class PatternFinding {
    final Severity severity;
    final String title;
    final String detail;

    PatternFinding(Severity severity, String title, String detail) {
      this.severity = severity;
      this.title = title;
      this.detail = detail;
    }
  }

  /** Core 2D spread, variance, and centroid statistics for a set of (x, y) points. */
  static final class ClusterStats {
    final int pointCount;
    final double pointDiameterMm;
    final double centroidXMm;
    final double centroidYMm;
    final double centroidOffsetMm;
    final double extremeSpreadCenterMm;
    final double extremeSpreadEdgeMm;
    final int farthestIndexA;
    final int farthestIndexB;
    final double meanRadiusMm;
    final double varianceXMm2;
    final double varianceYMm2;
    final double stdDevXMm;
    final double stdDevYMm;
    final double spreadXMm;
    final double spreadYMm;
    final double minXMm;
    final double maxXMm;
    final double minYMm;
    final double maxYMm;

    ClusterStats(
        int pointCount,
        double pointDiameterMm,
        double centroidXMm,
        double centroidYMm,
        double centroidOffsetMm,
        double extremeSpreadCenterMm,
        double extremeSpreadEdgeMm,
        int farthestIndexA,
        int farthestIndexB,
        double meanRadiusMm,
        double varianceXMm2,
        double varianceYMm2,
        double stdDevXMm,
        double stdDevYMm,
        double spreadXMm,
        double spreadYMm,
        double minXMm,
        double maxXMm,
        double minYMm,
        double maxYMm) {
      this.pointCount = pointCount;
      this.pointDiameterMm = pointDiameterMm;
      this.centroidXMm = centroidXMm;
      this.centroidYMm = centroidYMm;
      this.centroidOffsetMm = centroidOffsetMm;
      this.extremeSpreadCenterMm = extremeSpreadCenterMm;
      this.extremeSpreadEdgeMm = extremeSpreadEdgeMm;
      this.farthestIndexA = farthestIndexA;
      this.farthestIndexB = farthestIndexB;
      this.meanRadiusMm = meanRadiusMm;
      this.varianceXMm2 = varianceXMm2;
      this.varianceYMm2 = varianceYMm2;
      this.stdDevXMm = stdDevXMm;
      this.stdDevYMm = stdDevYMm;
      this.spreadXMm = spreadXMm;
      this.spreadYMm = spreadYMm;
      this.minXMm = minXMm;
      this.maxXMm = maxXMm;
      this.minYMm = minYMm;
      this.maxYMm = maxYMm;
    }

    static ClusterStats empty(double pointDiameterMm) {
      return new ClusterStats(
          0, pointDiameterMm, 0, 0, 0, 0, 0, -1, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    }

    boolean hasSpread() {
      return pointCount >= 2;
    }

    /** Vertical-to-horizontal standard deviation ratio ({@code sigmaY / sigmaX}), or NaN if 0. */
    double verticalToHorizontalRatio() {
      if (stdDevXMm <= 1e-9) return stdDevYMm <= 1e-9 ? 1.0 : Double.POSITIVE_INFINITY;
      return stdDevYMm / stdDevXMm;
    }

    String horizontalDirectionLabel() {
      if (Math.abs(centroidXMm) < 0.05) return "0,0 mm (midden)";
      return formatFixed(Math.abs(centroidXMm), 2)
          + " mm "
          + (centroidXMm > 0 ? "rechts" : "links");
    }

    String verticalDirectionLabel() {
      if (Math.abs(centroidYMm) < 0.05) return "0,0 mm (midden)";
      return formatFixed(Math.abs(centroidYMm), 2)
          + " mm "
          + (centroidYMm > 0 ? "boven" : "onder");
    }

    String centroidSummary() {
      if (pointCount == 0) return "Geen datapunten";
      if (centroidOffsetMm < 0.05) return "Op het middelpunt (0,0 mm)";
      return horizontalDirectionLabel() + " · " + verticalDirectionLabel();
    }
  }

  /** One detected statistical outlier point with distance to robust cluster core. */
  static final class OutlierInfo {
    final int index;
    final DataPoint point;
    final double distanceFromCoreMm;
    final double modifiedZScore;

    OutlierInfo(int index, DataPoint point, double distanceFromCoreMm, double modifiedZScore) {
      this.index = index;
      this.point = point;
      this.distanceFromCoreMm = distanceFromCoreMm;
      this.modifiedZScore = modifiedZScore;
    }
  }

  /** Complete cluster report for a single point set (inclusive and exclusive of outliers). */
  static final class ClusterReport {
    final List<DataPoint> points;
    final double pointDiameterMm;
    final ClusterStats inclusive;
    final ClusterStats exclusive;
    final List<OutlierInfo> outliers;
    final Set<String> outlierIds;
    final double robustCenterXMm;
    final double robustCenterYMm;
    final double medianRadiusMm;
    final double madRadiusMm;
    final double esCenterReductionPct;
    final double esEdgeReductionPct;
    final double meanRadiusReductionPct;
    final double centroidShiftMm;
    final List<PatternFinding> findings;

    ClusterReport(
        List<DataPoint> points,
        double pointDiameterMm,
        ClusterStats inclusive,
        ClusterStats exclusive,
        List<OutlierInfo> outliers,
        Set<String> outlierIds,
        double robustCenterXMm,
        double robustCenterYMm,
        double medianRadiusMm,
        double madRadiusMm,
        double esCenterReductionPct,
        double esEdgeReductionPct,
        double meanRadiusReductionPct,
        double centroidShiftMm,
        List<PatternFinding> findings) {
      this.points = Collections.unmodifiableList(points);
      this.pointDiameterMm = pointDiameterMm;
      this.inclusive = inclusive;
      this.exclusive = exclusive;
      this.outliers = Collections.unmodifiableList(outliers);
      this.outlierIds = Collections.unmodifiableSet(outlierIds);
      this.robustCenterXMm = robustCenterXMm;
      this.robustCenterYMm = robustCenterYMm;
      this.medianRadiusMm = medianRadiusMm;
      this.madRadiusMm = madRadiusMm;
      this.esCenterReductionPct = esCenterReductionPct;
      this.esEdgeReductionPct = esEdgeReductionPct;
      this.meanRadiusReductionPct = meanRadiusReductionPct;
      this.centroidShiftMm = centroidShiftMm;
      this.findings = Collections.unmodifiableList(findings);
    }

    boolean hasOutliers() {
      return !outliers.isEmpty();
    }
  }

  /** Per-sub-diagram cluster analysis entry (1..25 for BR50, or single entry for ISSF). */
  static final class BullClusterSummary {
    final int bullIndex;
    final BullScore bullScore;
    final ClusterReport cluster;

    BullClusterSummary(int bullIndex, BullScore bullScore, ClusterReport cluster) {
      this.bullIndex = bullIndex;
      this.bullScore = bullScore;
      this.cluster = cluster;
    }

    int pointCount() {
      return cluster.points.size();
    }

    boolean hasSpread() {
      return cluster.inclusive.hasSpread();
    }
  }

  /** Full analysis for either a BR50 sheet (per-bull + sheet-wide) or an ISSF target. */
  static final class SheetAnalysis {
    final GeometryData geometry;
    final SheetScore score;
    final ClusterReport overall;
    final List<BullClusterSummary> perBull;
    final int bullsWithPoints;
    final int bullsWithSpread;
    final double meanBullExtremeSpreadCenterMm;
    final double meanBullExtremeSpreadEdgeMm;
    final double meanBullMeanRadiusMm;
    final double meanBullCentroidOffsetMm;
    final double minBullExtremeSpreadCenterMm;
    final double maxBullExtremeSpreadCenterMm;
    final int bestClusterBullIndex;
    final int worstClusterBullIndex;
    final int totalPerBullOutliers;
    final int bullsWithOutliers;
    final List<PatternFinding> sheetFindings;

    SheetAnalysis(
        GeometryData geometry,
        SheetScore score,
        ClusterReport overall,
        List<BullClusterSummary> perBull,
        int bullsWithPoints,
        int bullsWithSpread,
        double meanBullExtremeSpreadCenterMm,
        double meanBullExtremeSpreadEdgeMm,
        double meanBullMeanRadiusMm,
        double meanBullCentroidOffsetMm,
        double minBullExtremeSpreadCenterMm,
        double maxBullExtremeSpreadCenterMm,
        int bestClusterBullIndex,
        int worstClusterBullIndex,
        int totalPerBullOutliers,
        int bullsWithOutliers,
        List<PatternFinding> sheetFindings) {
      this.geometry = geometry;
      this.score = score;
      this.overall = overall;
      this.perBull = Collections.unmodifiableList(perBull);
      this.bullsWithPoints = bullsWithPoints;
      this.bullsWithSpread = bullsWithSpread;
      this.meanBullExtremeSpreadCenterMm = meanBullExtremeSpreadCenterMm;
      this.meanBullExtremeSpreadEdgeMm = meanBullExtremeSpreadEdgeMm;
      this.meanBullMeanRadiusMm = meanBullMeanRadiusMm;
      this.meanBullCentroidOffsetMm = meanBullCentroidOffsetMm;
      this.minBullExtremeSpreadCenterMm = minBullExtremeSpreadCenterMm;
      this.maxBullExtremeSpreadCenterMm = maxBullExtremeSpreadCenterMm;
      this.bestClusterBullIndex = bestClusterBullIndex;
      this.worstClusterBullIndex = worstClusterBullIndex;
      this.totalPerBullOutliers = totalPerBullOutliers;
      this.bullsWithOutliers = bullsWithOutliers;
      this.sheetFindings = Collections.unmodifiableList(sheetFindings);
    }
  }

  /** Cross-session 2D cluster summary for the Evolutie screen. */
  static final class MultiSessionSummary {
    final int sessionCount;
    final double meanExtremeSpreadCenterMm;
    final double meanExtremeSpreadEdgeMm;
    final double meanMeanRadiusMm;
    final double meanCentroidOffsetMm;
    final int sessionsWithOutliers;
    final int totalOutliers;
    final int verticalDominantSessions;
    final int horizontalDominantSessions;

    MultiSessionSummary(
        int sessionCount,
        double meanExtremeSpreadCenterMm,
        double meanExtremeSpreadEdgeMm,
        double meanMeanRadiusMm,
        double meanCentroidOffsetMm,
        int sessionsWithOutliers,
        int totalOutliers,
        int verticalDominantSessions,
        int horizontalDominantSessions) {
      this.sessionCount = sessionCount;
      this.meanExtremeSpreadCenterMm = meanExtremeSpreadCenterMm;
      this.meanExtremeSpreadEdgeMm = meanExtremeSpreadEdgeMm;
      this.meanMeanRadiusMm = meanMeanRadiusMm;
      this.meanCentroidOffsetMm = meanCentroidOffsetMm;
      this.sessionsWithOutliers = sessionsWithOutliers;
      this.totalOutliers = totalOutliers;
      this.verticalDominantSessions = verticalDominantSessions;
      this.horizontalDominantSessions = horizontalDominantSessions;
    }
  }

  /** Computes raw {@link ClusterStats} directly from non-miss (x, y) coordinates. */
  static ClusterStats computeStats(List<DataPoint> points, double pointDiameterMm) {
    int n = points.size();
    if (n == 0) return ClusterStats.empty(pointDiameterMm);

    double sumX = 0;
    double sumY = 0;
    double minX = Double.POSITIVE_INFINITY;
    double maxX = Double.NEGATIVE_INFINITY;
    double minY = Double.POSITIVE_INFINITY;
    double maxY = Double.NEGATIVE_INFINITY;

    for (DataPoint p : points) {
      double x = p.xDouble();
      double y = p.yDouble();
      sumX += x;
      sumY += y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }

    double cx = sumX / n;
    double cy = sumY / n;
    double centroidOffset = Math.hypot(cx, cy);

    double sumRadius = 0;
    double sumSqX = 0;
    double sumSqY = 0;
    for (DataPoint p : points) {
      double dx = p.xDouble() - cx;
      double dy = p.yDouble() - cy;
      sumRadius += Math.hypot(dx, dy);
      sumSqX += dx * dx;
      sumSqY += dy * dy;
    }
    double meanRadius = sumRadius / n;
    double varX = n >= 2 ? sumSqX / (n - 1) : 0.0;
    double varY = n >= 2 ? sumSqY / (n - 1) : 0.0;
    double sdX = Math.sqrt(varX);
    double sdY = Math.sqrt(varY);

    double maxDistSq = -1.0;
    int farA = -1;
    int farB = -1;
    if (n >= 2) {
      for (int i = 0; i < n - 1; i++) {
        double xi = points.get(i).xDouble();
        double yi = points.get(i).yDouble();
        for (int j = i + 1; j < n; j++) {
          double dx = xi - points.get(j).xDouble();
          double dy = yi - points.get(j).yDouble();
          double d2 = dx * dx + dy * dy;
          if (d2 > maxDistSq) {
            maxDistSq = d2;
            farA = i;
            farB = j;
          }
        }
      }
    }
    double esCenter = maxDistSq > 0 ? Math.sqrt(maxDistSq) : 0.0;
    double esEdge = esCenter + pointDiameterMm;

    return new ClusterStats(
        n,
        pointDiameterMm,
        cx,
        cy,
        centroidOffset,
        esCenter,
        esEdge,
        farA,
        farB,
        meanRadius,
        varX,
        varY,
        sdX,
        sdY,
        maxX - minX,
        maxY - minY,
        minX,
        maxX,
        minY,
        maxY);
  }

  /**
   * Analyzes one list of (x, y) coordinates (ignoring explicit misses) with robust geometric-median
   * + MAD radial outlier detection, returning full statistics both inclusive and exclusive of
   * outliers.
   */
  static ClusterReport analyzeCluster(
      List<DataPoint> source, double pointDiameterMm, Profile profile, boolean includeBullInLabel) {
    List<DataPoint> pts = new ArrayList<>();
    for (DataPoint p : source) {
      if (!p.miss) pts.add(p);
    }
    ClusterStats inclusive = computeStats(pts, pointDiameterMm);
    int n = pts.size();
    if (n == 0) {
      return new ClusterReport(
          pts,
          pointDiameterMm,
          inclusive,
          inclusive,
          Collections.emptyList(),
          Collections.emptySet(),
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          Collections.emptyList());
    }

    double[] robustCenter = geometricMedian(pts);
    double rcx = robustCenter[0];
    double rcy = robustCenter[1];
    double[] radii = new double[n];
    for (int i = 0; i < n; i++) {
      radii[i] = Math.hypot(pts.get(i).xDouble() - rcx, pts.get(i).yDouble() - rcy);
    }
    double medianRadius = median(radii);
    double[] absDevs = new double[n];
    for (int i = 0; i < n; i++) absDevs[i] = Math.abs(radii[i] - medianRadius);
    double mad = median(absDevs);
    double robustSigma = MAD_SCALE * mad;

    List<OutlierInfo> candidates = new ArrayList<>();
    if (n >= 4) {
      if (mad > 1e-9) {
        double effSigma = Math.max(robustSigma, MIN_EFFECTIVE_SIGMA_MM);
        for (int i = 0; i < n; i++) {
          double delta = radii[i] - medianRadius;
          if (delta > 0) {
            double z = delta / effSigma;
            if (z > OUTLIER_Z_THRESHOLD) {
              candidates.add(new OutlierInfo(i, pts.get(i), radii[i], z));
            }
          }
        }
      } else {
        double threshold = Math.max(2.5 * medianRadius, ZERO_MAD_MIN_RADIUS_MM);
        for (int i = 0; i < n; i++) {
          if (radii[i] > threshold) {
            double z = (radii[i] - medianRadius) / MIN_EFFECTIVE_SIGMA_MM;
            candidates.add(new OutlierInfo(i, pts.get(i), radii[i], z));
          }
        }
      }
    }

    // Keep at least 3 inliers so the core cluster remains statistically meaningful.
    int maxAllowedOutliers = Math.max(0, n - 3);
    if (candidates.size() > maxAllowedOutliers) {
      candidates.sort(Comparator.comparingDouble((OutlierInfo o) -> o.distanceFromCoreMm).reversed());
      candidates = new ArrayList<>(candidates.subList(0, maxAllowedOutliers));
    }
    candidates.sort(Comparator.comparingInt(o -> o.index));

    Set<String> outlierIds = new LinkedHashSet<>();
    for (OutlierInfo info : candidates) outlierIds.add(info.point.id);

    ClusterStats exclusive;
    if (outlierIds.isEmpty()) {
      exclusive = inclusive;
    } else {
      List<DataPoint> inliers = new ArrayList<>(n - outlierIds.size());
      for (DataPoint p : pts) {
        if (!outlierIds.contains(p.id)) inliers.add(p);
      }
      exclusive = computeStats(inliers, pointDiameterMm);
    }

    double esCenterRed = reductionPct(inclusive.extremeSpreadCenterMm, exclusive.extremeSpreadCenterMm);
    double esEdgeRed = reductionPct(inclusive.extremeSpreadEdgeMm, exclusive.extremeSpreadEdgeMm);
    double mrRed = reductionPct(inclusive.meanRadiusMm, exclusive.meanRadiusMm);
    double centroidShift =
        Math.hypot(
            inclusive.centroidXMm - exclusive.centroidXMm,
            inclusive.centroidYMm - exclusive.centroidYMm);

    List<PatternFinding> findings =
        diagnoseCluster(
            profile,
            inclusive,
            exclusive,
            candidates,
            esCenterRed,
            mrRed,
            includeBullInLabel);

    return new ClusterReport(
        pts,
        pointDiameterMm,
        inclusive,
        exclusive,
        candidates,
        outlierIds,
        rcx,
        rcy,
        medianRadius,
        mad,
        esCenterRed,
        esEdgeRed,
        mrRed,
        centroidShift,
        findings);
  }

  /** Performs the full 2D scoring and cluster analysis for an ISSF or BR50 sheet. */
  static SheetAnalysis analyzeSheet(GeometryData geometry) {
    SheetScore score = scoreSheet(geometry);
    Profile profile = geometry.profile;
    double diameter = geometry.pointDiameterMm.doubleValue();

    ClusterReport overall = analyzeCluster(geometry.points, diameter, profile, profile.isBr50());

    List<BullClusterSummary> perBull = new ArrayList<>(profile.bullCount);
    int bullsWithPoints = 0;
    int bullsWithSpread = 0;
    double sumBullEsCenter = 0;
    double sumBullEsEdge = 0;
    double sumBullMr = 0;
    double sumBullOffset = 0;
    double minBullEs = Double.POSITIVE_INFINITY;
    double maxBullEs = Double.NEGATIVE_INFINITY;
    int bestBullIdx = -1;
    int worstBullIdx = -1;
    int totalPerBullOutliers = 0;
    int bullsWithOutliers = 0;

    for (int b = 0; b < profile.bullCount; b++) {
      BullScore bs = score.bullScores.get(b);
      List<DataPoint> bullPts = new ArrayList<>();
      for (PointScore ps : bs.pointScores) {
        if (!ps.point.miss) bullPts.add(ps.point);
      }
      ClusterReport bullReport =
          profile.isBr50()
              ? analyzeCluster(bullPts, diameter, profile, false)
              : overall;
      BullClusterSummary summary = new BullClusterSummary(b, bs, bullReport);
      perBull.add(summary);

      if (!bullPts.isEmpty()) {
        bullsWithPoints++;
        sumBullOffset += bullReport.inclusive.centroidOffsetMm;
      }
      if (bullReport.inclusive.hasSpread()) {
        bullsWithSpread++;
        double es = bullReport.inclusive.extremeSpreadCenterMm;
        sumBullEsCenter += es;
        sumBullEsEdge += bullReport.inclusive.extremeSpreadEdgeMm;
        sumBullMr += bullReport.inclusive.meanRadiusMm;
        if (es < minBullEs) {
          minBullEs = es;
          bestBullIdx = b;
        }
        if (es > maxBullEs) {
          maxBullEs = es;
          worstBullIdx = b;
        }
      }
      if (bullReport.hasOutliers()) {
        bullsWithOutliers++;
        totalPerBullOutliers += bullReport.outliers.size();
      }
    }

    double meanBullEsCenter = bullsWithSpread > 0 ? sumBullEsCenter / bullsWithSpread : 0;
    double meanBullEsEdge = bullsWithSpread > 0 ? sumBullEsEdge / bullsWithSpread : 0;
    double meanBullMr = bullsWithSpread > 0 ? sumBullMr / bullsWithSpread : 0;
    double meanBullOffset = bullsWithPoints > 0 ? sumBullOffset / bullsWithPoints : 0;
    if (bullsWithSpread == 0) {
      minBullEs = 0;
      maxBullEs = 0;
    }

    List<PatternFinding> sheetFindings = new ArrayList<>(overall.findings);
    if (profile.isBr50() && bullsWithOutliers >= 2) {
      StringBuilder bullList = new StringBuilder();
      for (BullClusterSummary bs : perBull) {
        if (bs.cluster.hasOutliers()) {
          if (bullList.length() > 0) bullList.append(", ");
          bullList.append("vak ").append(bs.bullIndex + 1);
        }
      }
      sheetFindings.add(
          new PatternFinding(
              Severity.ATTENTION,
              "Terugkerende uitschieters in meerdere vakken",
              totalPerBullOutliers
                  + " uitschieters verdeeld over "
                  + bullsWithOutliers
                  + " sub-diagrammen ("
                  + bullList
                  + ")."));
    }

    return new SheetAnalysis(
        geometry,
        score,
        overall,
        perBull,
        bullsWithPoints,
        bullsWithSpread,
        meanBullEsCenter,
        meanBullEsEdge,
        meanBullMr,
        meanBullOffset,
        minBullEs,
        maxBullEs,
        bestBullIdx,
        worstBullIdx,
        totalPerBullOutliers,
        bullsWithOutliers,
        sheetFindings);
  }

  /** Aggregates 2D cluster statistics across multiple saved sessions for Evolutie. */
  static MultiSessionSummary summarizeSessions(List<Logbook.Turn> turns) {
    int count = 0;
    double sumEsCenter = 0;
    double sumEsEdge = 0;
    double sumMr = 0;
    double sumOffset = 0;
    int withOutliers = 0;
    int totalOutliers = 0;
    int vertDom = 0;
    int horizDom = 0;
    for (Logbook.Turn t : turns) {
      if (t.scores.geometry == null || !t.scores.geometry.hasPoints()) continue;
      SheetAnalysis analysis = analyzeSheet(t.scores.geometry);
      ClusterStats s = analysis.overall.inclusive;
      if (!s.hasSpread()) continue;
      count++;
      sumEsCenter += s.extremeSpreadCenterMm;
      sumEsEdge += s.extremeSpreadEdgeMm;
      sumMr += s.meanRadiusMm;
      sumOffset += s.centroidOffsetMm;
      if (analysis.overall.hasOutliers()) {
        withOutliers++;
        totalOutliers += analysis.overall.outliers.size();
      }
      ClusterStats core = analysis.overall.exclusive;
      if (core.stdDevYMm >= 1.5 * Math.max(core.stdDevXMm, 0.05) && core.stdDevYMm - core.stdDevXMm >= 0.5)
        vertDom++;
      else if (core.stdDevXMm >= 1.5 * Math.max(core.stdDevYMm, 0.05) && core.stdDevXMm - core.stdDevYMm >= 0.5)
        horizDom++;
    }
    if (count == 0) return new MultiSessionSummary(0, 0, 0, 0, 0, 0, 0, 0, 0);
    return new MultiSessionSummary(
        count,
        sumEsCenter / count,
        sumEsEdge / count,
        sumMr / count,
        sumOffset / count,
        withOutliers,
        totalOutliers,
        vertDom,
        horizDom);
  }

  private static List<PatternFinding> diagnoseCluster(
      Profile profile,
      ClusterStats inclusive,
      ClusterStats exclusive,
      List<OutlierInfo> outliers,
      double esCenterRed,
      double mrRed,
      boolean includeBullInLabel) {
    List<PatternFinding> findings = new ArrayList<>();
    if (inclusive.pointCount == 0) return findings;

    if (inclusive.pointCount == 1) {
      findings.add(
          new PatternFinding(
              Severity.INFO,
              "Nog te weinig punten voor spreiding",
              "Plaats minstens 2 punten om maximale spreiding, gemiddelde straal en X/Y-variantie te"
                  + " berekenen."));
      return findings;
    }

    // 1. Outlier impact diagnostic
    if (!outliers.isEmpty()) {
      StringBuilder which = new StringBuilder();
      for (int i = 0; i < Math.min(3, outliers.size()); i++) {
        OutlierInfo o = outliers.get(i);
        if (i > 0) which.append(", ");
        if (includeBullInLabel) which.append("vak ").append(o.point.bullIndex + 1).append(" ");
        which
            .append("(")
            .append(formatSigned(o.point.xDouble(), 1))
            .append("; ")
            .append(formatSigned(o.point.yDouble(), 1))
            .append(" mm)");
      }
      if (outliers.size() > 3) which.append(" +").append(outliers.size() - 3);
      String title =
          outliers.size() == 1
              ? "1 uitschieter gedetecteerd"
              : outliers.size() + " uitschieters gedetecteerd";
      findings.add(
          new PatternFinding(
              Severity.ATTENTION,
              title,
              "Zonder uitschieter(s) "
                  + which
                  + " daalt de maximale spreiding van "
                  + formatFixed(inclusive.extremeSpreadCenterMm, 2)
                  + " naar "
                  + formatFixed(exclusive.extremeSpreadCenterMm, 2)
                  + " mm (−"
                  + formatFixed(esCenterRed, 0)
                  + "%) en de gemiddelde straal met −"
                  + formatFixed(mrRed, 0)
                  + "%."));
    }

    // 2. Axis asymmetry diagnostic (evaluated on core cluster so one flyer does not mask symmetry)
    ClusterStats core = exclusive.hasSpread() ? exclusive : inclusive;
    double minAxisDiff = profile.isBr50() ? 0.5 : 2.5;
    if (core.stdDevYMm - core.stdDevXMm >= minAxisDiff
        && (core.stdDevXMm <= 1e-6 || core.stdDevYMm / core.stdDevXMm >= 1.5)) {
      String factor =
          core.stdDevXMm <= 0.05
              ? "sterk dominant"
              : formatFixed(core.stdDevYMm / core.stdDevXMm, 1) + "× groter dan horizontaal";
      findings.add(
          new PatternFinding(
              Severity.ATTENTION,
              "Opvallend meer verticale spreiding (Y-as)",
              "Verticale standaardafwijking σy = "
                  + formatFixed(core.stdDevYMm, 2)
                  + " mm tegenover σx = "
                  + formatFixed(core.stdDevXMm, 2)
                  + " mm ("
                  + factor
                  + "). Let op ademhaling, hoogte-uitlijning of verticale stabiliteit."));
    } else if (core.stdDevXMm - core.stdDevYMm >= minAxisDiff
        && (core.stdDevYMm <= 1e-6 || core.stdDevXMm / core.stdDevYMm >= 1.5)) {
      String factor =
          core.stdDevYMm <= 0.05
              ? "sterk dominant"
              : formatFixed(core.stdDevXMm / core.stdDevYMm, 1) + "× groter dan verticaal";
      findings.add(
          new PatternFinding(
              Severity.ATTENTION,
              "Opvallend meer horizontale spreiding (X-as)",
              "Horizontale standaardafwijking σx = "
                  + formatFixed(core.stdDevXMm, 2)
                  + " mm tegenover σy = "
                  + formatFixed(core.stdDevYMm, 2)
                  + " mm ("
                  + factor
                  + "). Let op trekkerdruk, zijwaartse wind of horizontale houding."));
    }

    // 3. Centroid offset (POI bias from 0,0)
    double shiftThresholdMm = profile.isBr50() ? 1.5 : 8.0;
    if (core.centroidOffsetMm >= shiftThresholdMm
        && (core.meanRadiusMm <= 1e-6 || core.centroidOffsetMm >= 0.6 * core.meanRadiusMm)) {
      findings.add(
          new PatternFinding(
              Severity.ATTENTION,
              "Zwaartepunt wijkt af van het middelpunt (0, 0)",
              "Gemiddelde positie ligt "
                  + formatFixed(core.centroidOffsetMm, 2)
                  + " mm uit het midden ("
                  + core.centroidSummary()
                  + "). Controleer nulpunt of richtmiddelen."));
    }

    // 4. Positive compactness summary when balanced & clean
    if (findings.isEmpty()) {
      findings.add(
          new PatternFinding(
              Severity.OK,
              "Gebalanceerde cluster zonder uitschieters",
              "Compacte spreiding (gem. straal "
                  + formatFixed(inclusive.meanRadiusMm, 2)
                  + " mm) met zwaartepunt dicht bij (0, 0) en gelijkmatige X/Y-verdeling."));
    }
    return findings;
  }

  /**
   * Computes the rotation-invariant 2D geometric median (L1 median) via Weiszfeld's algorithm,
   * initialized at the componentwise median.
   */
  private static double[] geometricMedian(List<DataPoint> pts) {
    int n = pts.size();
    double[] xs = new double[n];
    double[] ys = new double[n];
    for (int i = 0; i < n; i++) {
      xs[i] = pts.get(i).xDouble();
      ys[i] = pts.get(i).yDouble();
    }
    double mx = median(xs);
    double my = median(ys);
    if (n <= 2) return new double[] {mx, my};

    for (int iter = 0; iter < 40; iter++) {
      double numX = 0;
      double numY = 0;
      double den = 0;
      int exactHits = 0;
      for (int i = 0; i < n; i++) {
        double dx = pts.get(i).xDouble() - mx;
        double dy = pts.get(i).yDouble() - my;
        double dist = Math.hypot(dx, dy);
        if (dist < 1e-9) {
          exactHits++;
          continue;
        }
        double w = 1.0 / dist;
        numX += pts.get(i).xDouble() * w;
        numY += pts.get(i).yDouble() * w;
        den += w;
      }
      if (den <= 1e-12) break;
      double tx = numX / den;
      double ty = numY / den;
      double nextX = tx;
      double nextY = ty;
      if (exactHits > 0) {
        double rx = 0;
        double ry = 0;
        for (int i = 0; i < n; i++) {
          double dx = pts.get(i).xDouble() - mx;
          double dy = pts.get(i).yDouble() - my;
          double dist = Math.hypot(dx, dy);
          if (dist >= 1e-9) {
            rx += dx / dist;
            ry += dy / dist;
          }
        }
        double rNorm = Math.hypot(rx, ry);
        if (rNorm <= exactHits) break;
        double gamma = Math.min(1.0, exactHits / rNorm);
        nextX = (1.0 - gamma) * tx + gamma * mx;
        nextY = (1.0 - gamma) * ty + gamma * my;
      }
      double step = Math.hypot(nextX - mx, nextY - my);
      mx = nextX;
      my = nextY;
      if (step < 1e-7) break;
    }
    return new double[] {mx, my};
  }

  static double median(double[] values) {
    double[] sorted = values.clone();
    Arrays.sort(sorted);
    int n = sorted.length;
    if (n == 0) return 0;
    return (n & 1) == 1 ? sorted[n / 2] : 0.5 * (sorted[n / 2 - 1] + sorted[n / 2]);
  }

  private static double reductionPct(double before, double after) {
    if (before <= 1e-9 || after >= before) return 0.0;
    return (before - after) / before * 100.0;
  }

  private ClusterAnalyzer() {}
}
