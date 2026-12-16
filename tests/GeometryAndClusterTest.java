package org.scorelog.manual;

import static org.scorelog.manual.ClusterAnalyzer.*;
import static org.scorelog.manual.Logbook.*;
import static org.scorelog.manual.TargetGeometry.*;

import java.math.BigDecimal;
import java.util.*;

/** Comprehensive unit tests for exact 2D boundary scoring, BR50 scoring, and cluster analysis. */
public final class GeometryAndClusterTest {
  private static int count;

  private static void check(boolean ok, String why) {
    if (!ok) throw new AssertionError("FAILED: " + why);
    count++;
  }

  private static void checkClose(double actual, double expected, double tol, String why) {
    if (Double.isNaN(actual) || Math.abs(actual - expected) > tol) {
      throw new AssertionError(
          "FAILED: " + why + " (expected=" + expected + ", actual=" + actual + ")");
    }
    count++;
  }

  private static DataPoint pt(String id, int bull, String x, String y) {
    return new DataPoint(id, bull, new BigDecimal(x), new BigDecimal(y), false);
  }

  private static DataPoint pt(int bull, String x, String y) {
    return DataPoint.create(bull, new BigDecimal(x), new BigDecimal(y), false);
  }

  private static DataPoint missPt(int bull) {
    return DataPoint.create(bull, BigDecimal.ZERO, BigDecimal.ZERO, true);
  }

  public static void main(String[] args) {
    testExactInwardAndOutwardBoundariesIssf();
    testExactInwardAndOutwardBoundariesBr50();
    testMonotonicityAllProfilesAndModes();
    testBr50ScoringAndLedgerSync();
    testIssfScoringAndLedgerSync();
    testExtremeSpreadCentroidAndVariance();
    testRobustOutlierDetectionInclusiveVsExclusive();
    testBr50PerBullAndAggregatedAnalysis();
    testPatternDiagnosticsAndMultiSessionSummary();
    System.out.println("PASS " + count + " geometry & cluster checks");
  }

  private static void testExactInwardAndOutwardBoundariesIssf() {
    BigDecimal d22 = new BigDecimal("5.60"); // radius b = 2.80

    // ISSF Precision ring 10: outerDiameter = 50 -> R = 25.00
    // Inward threshold: R + b = 27.80
    PointScore inExactAxis = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "27.80", "0"));
    check(inExactAxis.rawScore == 10 && inExactAxis.exactTangent && inExactAxis.edgeAffected, "ISSF inward exact axis tangent 10");

    PointScore inJustOut = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "27.8001", "0"));
    check(inJustOut.rawScore == 9 && !inJustOut.exactTangent, "ISSF inward 0.0001 mm outside drops to 9");

    // Exact Pythagorean diagonal tangent: (16.68, 22.24) -> 16.68^2 + 22.24^2 = 772.84 = 27.80^2 exactly!
    PointScore inExactDiag = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "16.68", "22.24"));
    check(inExactDiag.rawScore == 10 && inExactDiag.exactTangent, "ISSF inward exact diagonal Pythagorean tangent 10");

    PointScore inJustOutDiag = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "16.6801", "22.24"));
    check(inJustOutDiag.rawScore == 9, "ISSF inward 0.0001 mm beyond diagonal tangent drops to 9");

    // ISSF Precision Inner-10 (X): outerDiameter = 25 -> R_x = 12.50, inward threshold = 15.30
    PointScore inXExact = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "-15.30", "0"));
    check(inXExact.rawScore == 10 && inXExact.rawInnerTen && inXExact.exactTangent, "ISSF inward exact X tangent");
    PointScore inXOut = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "-15.3001", "0"));
    check(inXOut.rawScore == 10 && !inXOut.rawInnerTen, "ISSF inward just outside X is plain 10");

    // ISSF Precision outer ring 1: R = 250.00, inward threshold = 252.80
    check(evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "252.80", "0")).rawScore == 1, "ISSF inward ring 1 tangent");
    check(evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.INWARD, d22, pt(0, "252.8001", "0")).rawScore == 0, "ISSF inward outside ring 1 is 0");

    // ISSF Precision OUTWARD ring 10: R - b = 22.20
    PointScore outExactAxis = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "22.20", "0"));
    check(outExactAxis.rawScore == 10 && outExactAxis.exactTangent, "ISSF outward exact axis inner tangent 10");

    PointScore outJustCross = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "22.2001", "0"));
    check(outJustCross.rawScore == 9 && outJustCross.edgeAffected, "ISSF outward crossing ring 10 outward drops to 9");

    // Exact Pythagorean diagonal inner tangent: (13.32, 17.76) -> d = 22.20 exactly!
    PointScore outExactDiag = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "-13.32", "-17.76"));
    check(outExactDiag.rawScore == 10 && outExactDiag.exactTangent, "ISSF outward exact diagonal Pythagorean tangent 10");

    PointScore outJustOutDiag = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "-13.3201", "-17.76"));
    check(outJustOutDiag.rawScore == 9, "ISSF outward 0.0001 mm beyond diagonal inner tangent drops to 9");

    // ISSF Precision OUTWARD Inner-10 (X): R_x - b = 12.50 - 2.80 = 9.70
    PointScore outXExact = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "0", "9.70"));
    check(outXExact.rawScore == 10 && outXExact.rawInnerTen && outXExact.exactTangent, "ISSF outward exact X tangent");
    PointScore outXOut = evaluatePoint(Profile.ISSF_PRECISION, EdgeMode.OUTWARD, d22, pt(0, "0", "9.7001"));
    check(outXOut.rawScore == 10 && !outXOut.rawInnerTen, "ISSF outward just outside X is plain 10");

    // ISSF Rapid Fire ring 10 (R=50) & ring 5 (R=250)
    check(evaluatePoint(Profile.ISSF_RAPID, EdgeMode.INWARD, d22, pt(0, "52.80", "0")).rawScore == 10, "Rapid Fire inward 10 tangent");
    check(evaluatePoint(Profile.ISSF_RAPID, EdgeMode.INWARD, d22, pt(0, "52.8001", "0")).rawScore == 9, "Rapid Fire inward 9");
    check(evaluatePoint(Profile.ISSF_RAPID, EdgeMode.OUTWARD, d22, pt(0, "47.20", "0")).rawScore == 10, "Rapid Fire outward 10 tangent");
    check(evaluatePoint(Profile.ISSF_RAPID, EdgeMode.OUTWARD, d22, pt(0, "47.2001", "0")).rawScore == 9, "Rapid Fire outward 9");
    check(evaluatePoint(Profile.ISSF_RAPID, EdgeMode.OUTWARD, d22, pt(0, "247.2001", "0")).rawScore == 0, "Rapid Fire outward outside ring 5 is 0");
  }

  private static void testExactInwardAndOutwardBoundariesBr50() {
    BigDecimal dBr50 = new BigDecimal("5.6896"); // .224" gauge -> b = 2.8448

    // BR50 Ring 10: R = 3.175
    // Inward threshold: 3.175 + 2.8448 = 6.0198
    PointScore brIn10 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "6.0198", "0"));
    check(brIn10.rawScore == 10 && brIn10.exactTangent, "BR50 inward exact 10 tangent");
    PointScore brIn9 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "6.0199", "0"));
    check(brIn9.rawScore == 9, "BR50 inward just outside 10 is 9");

    // BR50 X-dot: R_x = 0.396 -> inward threshold = 3.2408
    PointScore brInX = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "3.2408", "0"));
    check(brInX.rawScore == 10 && brInX.rawInnerTen && brInX.exactTangent, "BR50 inward exact X tangent");
    PointScore brInNoX = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "3.2409", "0"));
    check(brInNoX.rawScore == 10 && !brInNoX.rawInnerTen, "BR50 inward just outside X is plain 10");

    // BR50 Ring 5: R = 19.050 -> inward threshold = 21.8948; outside ring 5 inside 50x50 box scores 4!
    PointScore brIn5 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "21.8948", "0"));
    check(brIn5.rawScore == 5 && brIn5.exactTangent, "BR50 inward exact ring 5 tangent");
    PointScore brIn4 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "21.8949", "0"));
    check(brIn4.rawScore == 4 && brIn4.insideScoringBox, "BR50 inward outside ring 5 inside box scores 4");
    PointScore brCorner4 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.INWARD, dBr50, pt(0, "25", "25"));
    check(brCorner4.rawScore == 4 && brCorner4.insideScoringBox, "BR50 corner (25, 25) inside 50x50 box scores 4");

    // BR50 OUTWARD Ring 10: R - b = 3.175 - 2.8448 = 0.3302
    PointScore brOut10 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.OUTWARD, dBr50, pt(0, "0.3302", "0"));
    check(brOut10.rawScore == 10 && brOut10.rawInnerTen && brOut10.exactTangent, "BR50 outward exact 10 tangent + obliterated X-dot");
    PointScore brOut9 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.OUTWARD, dBr50, pt(0, "0.3303", "0"));
    check(brOut9.rawScore == 9 && !brOut9.rawInnerTen, "BR50 outward crossing 10 drops to 9");

    // BR50 OUTWARD Ring 5: R - b = 19.050 - 2.8448 = 16.2052 -> beyond scores 4 inside 50x50 box
    PointScore brOut5 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.OUTWARD, dBr50, pt(0, "16.2052", "0"));
    check(brOut5.rawScore == 5 && brOut5.exactTangent, "BR50 outward exact ring 5 tangent");
    PointScore brOut4 = evaluatePoint(Profile.WRABF_BR50, EdgeMode.OUTWARD, dBr50, pt(0, "16.2053", "0"));
    check(brOut4.rawScore == 4, "BR50 outward beyond ring 5 inside box scores 4");
  }

  private static void testMonotonicityAllProfilesAndModes() {
    for (Profile profile : Profile.values()) {
      for (EdgeMode mode : EdgeMode.values()) {
        int prev = Integer.MAX_VALUE;
        int steps = profile.isBr50() ? 250 : 270;
        double stepMm = profile.isBr50() ? 0.1 : 1.0;
        for (int i = 0; i <= steps; i++) {
          String x = String.format(Locale.US, "%.2f", i * stepMm);
          PointScore ps = evaluatePoint(profile, mode, profile.defaultDiameterMm, pt(0, x, "0"));
          check(
              ps.rawScore <= prev,
              "monotonicity " + profile + " " + mode + " at x=" + x + " (" + ps.rawScore + " <= " + prev + ")");
          prev = ps.rawScore;
        }
      }
    }
  }

  private static void testBr50ScoringAndLedgerSync() {
    // 1. Complete 25-bull BR50 sheet with mixed scores + duplicates (lowest counts, no penalty)
    List<DataPoint> pts = new ArrayList<>();
    // Bulls 0..19: center 10X (20 * 10 = 200, 20X)
    for (int b = 0; b < 20; b++) pts.add(pt(b, "0", "0"));
    // Bull 20: duplicate shots -> 10X and 8 -> lowest (8) counts, no X, no penalty
    pts.add(pt(20, "0", "0"));
    pts.add(pt(20, "11", "0")); // d=11: ring 8 is R=9.525 -> 9.525+2.8448=12.3698 -> score 8
    // Bull 21: tie on score 10 -> 10X and plain 10 -> plain 10 is lower, so NOT counted as X!
    pts.add(pt(21, "0", "0")); // 10X
    pts.add(pt(21, "5.0", "0")); // plain 10 (5.0 > 3.2408, <= 6.0198)
    // Bull 22: 4-point zone (d = 23 mm inside box) -> 4
    pts.add(pt(22, "23", "0"));
    // Bull 23: ring 7 (R=12.700, threshold 15.5448) at d=14 -> 7
    pts.add(pt(23, "14", "0"));
    // Bull 24: explicit miss -> 0
    pts.add(missPt(24));

    GeometryData data =
        new GeometryData(Profile.WRABF_BR50, EdgeMode.INWARD, BR50_DEFAULT_DIAMETER_MM, pts);
    SheetScore score = scoreSheet(data);

    // Expected total: 200 + 8 + 10 + 4 + 7 + 0 = 229, X-count = 20 (bull 21 plain 10 wins!)
    check(score.total == 229, "BR50 total 229 (actual=" + score.total + ")");
    check(score.maximum == 250, "BR50 fixed maximum 250");
    check(score.innerTenCount == 20, "BR50 X-count 20 (actual=" + score.innerTenCount + ")");
    check(score.filledBulls == 25 && score.openBulls == 0, "BR50 all 25 bulls filled");
    check(score.duplicatePoints == 2, "BR50 2 duplicate points ignored without penalty");
    check(score.missCount == 1, "BR50 1 explicit miss");
    check(score.isComplete(), "BR50 complete when all 25 bulls filled");

    // Sync to Scores & verify Ledger
    Scores scores = new Scores();
    syncToScores(scores, data);
    Turn saved = new Turn(Variant.BR50).update(scores, 100L);
    Ledger ledger = Ledger.stored(saved);
    check(ledger.complete() && ledger.source == Ledger.Source.CARD, "BR50 Ledger complete CARD");
    check("229".equals(ledger.total) && "250".equals(ledger.maximum), "BR50 Ledger total 229/250");
    check("8".equals(saved.scores.boxes[20]) && "4".equals(saved.scores.boxes[22]) && "0".equals(saved.scores.boxes[24]), "BR50 per-box synced scores");

    // 2. Partial BR50 sheet (only 3 bulls filled)
    List<DataPoint> partialPts = Arrays.asList(pt(0, "0", "0"), pt(4, "8", "0"), pt(12, "23", "0"));
    GeometryData partialData =
        new GeometryData(Profile.WRABF_BR50, EdgeMode.INWARD, BR50_DEFAULT_DIAMETER_MM, partialPts);
    Scores partialScores = new Scores();
    syncToScores(partialScores, partialData);
    Turn partialTurn = new Turn(Variant.BR50).update(partialScores, 200L);
    Ledger partialLedger = Ledger.stored(partialTurn);
    // Bull 0 = 10, Bull 4 (d=8, ring 9 threshold 6.35+2.8448=9.1948) = 9, Bull 12 = 4 -> subtotal 23
    check(!partialLedger.complete() && partialLedger.source == Ledger.Source.PARTIAL, "Partial BR50 stays PARTIAL");
    check("23".equals(partialLedger.page.amount) && partialLedger.page.filled == 3, "Partial BR50 subtotal 23 across 3 bulls");
  }

  private static void testIssfScoringAndLedgerSync() {
    List<DataPoint> pts =
        Arrays.asList(
            pt(0, "0", "0"), // 10X
            pt(0, "27.80", "0"), // 10 (exact inward tangent)
            pt(0, "52.80", "0"), // 9 (exact inward tangent)
            missPt(0)); // 0
    GeometryData data =
        new GeometryData(Profile.ISSF_PRECISION, EdgeMode.INWARD, ISSF_DEFAULT_DIAMETER_MM, pts);
    SheetScore score = scoreSheet(data);
    check(score.total == 29 && score.maximum == 40 && score.innerTenCount == 1, "ISSF total 29/40 (1X)");

    Scores scores = new Scores();
    syncToScores(scores, data);
    Turn turn = new Turn(Variant.ISSF).update(scores, 300L);
    Ledger ledger = Ledger.stored(turn);
    check(ledger.complete() && "29".equals(ledger.total) && "40".equals(ledger.maximum), "ISSF Ledger 29/40");
  }

  private static void testExtremeSpreadCentroidAndVariance() {
    // 3-4-5 right triangle: (0,0), (3,0), (0,4) -> ES center = 5.0, ES edge = 5.0 + 5.6 = 10.6
    List<DataPoint> tri = Arrays.asList(pt(0, "0", "0"), pt(0, "3", "0"), pt(0, "0", "4"));
    ClusterStats st = computeStats(tri, 5.60);
    checkClose(st.extremeSpreadCenterMm, 5.0, 1e-9, "3-4-5 Extreme Spread center-to-center");
    checkClose(st.extremeSpreadEdgeMm, 10.60, 1e-9, "3-4-5 Extreme Spread incl. diameter");
    checkClose(st.centroidXMm, 1.0, 1e-9, "3-4-5 centroid X = 1");
    checkClose(st.centroidYMm, 4.0 / 3.0, 1e-9, "3-4-5 centroid Y = 4/3");

    // Symmetric shifted rectangle: (2,-1), (4,-3), (2,-3), (4,-1)
    // Centroid = (3, -2), offset = sqrt(13), dx in {-1,+1}, dy in {-1,+1}
    // Sample variance: sum(dx^2)/(n-1) = 4/3 for both X and Y; Mean Radius = sqrt(2)
    List<DataPoint> rect =
        Arrays.asList(
            pt(0, "2", "-1"), pt(0, "4", "-3"), pt(0, "2", "-3"), pt(0, "4", "-1"));
    ClusterStats rs = computeStats(rect, 5.0);
    checkClose(rs.centroidXMm, 3.0, 1e-9, "rect centroid X");
    checkClose(rs.centroidYMm, -2.0, 1e-9, "rect centroid Y");
    checkClose(rs.centroidOffsetMm, Math.sqrt(13.0), 1e-9, "rect centroid offset from (0,0)");
    checkClose(rs.meanRadiusMm, Math.sqrt(2.0), 1e-9, "rect Mean Radius = sqrt(2)");
    checkClose(rs.varianceXMm2, 4.0 / 3.0, 1e-9, "rect X sample variance = 4/3");
    checkClose(rs.varianceYMm2, 4.0 / 3.0, 1e-9, "rect Y sample variance = 4/3");
    checkClose(rs.extremeSpreadCenterMm, Math.sqrt(8.0), 1e-9, "rect diagonal ES");
    checkClose(rs.extremeSpreadEdgeMm, Math.sqrt(8.0) + 5.0, 1e-9, "rect diagonal ES + diameter");
    check(rs.horizontalDirectionLabel().contains("rechts"), "positive X is rechts");
    check(rs.verticalDirectionLabel().contains("onder"), "negative Y is onder");
  }

  private static void testRobustOutlierDetectionInclusiveVsExclusive() {
    // 6 tight points around (1, 1) + 1 wild flyer at (25, 1) + 1 explicit miss (ignored in cluster)
    DataPoint flyer = pt("flyer-1", 0, "25", "1");
    List<DataPoint> pts =
        Arrays.asList(
            pt(0, "0.5", "0.8"),
            pt(0, "1.2", "1.1"),
            pt(0, "0.9", "1.4"),
            pt(0, "1.4", "0.7"),
            pt(0, "1.0", "1.0"),
            pt(0, "0.7", "0.9"),
            flyer,
            missPt(0));

    ClusterReport rep = analyzeCluster(pts, 5.60, Profile.ISSF_PRECISION, false);
    check(rep.points.size() == 7, "explicit miss excluded from cluster point count");
    check(rep.hasOutliers() && rep.outliers.size() == 1, "exactly 1 outlier detected");
    check(rep.outlierIds.contains("flyer-1"), "correct flyer point identified as outlier");
    check(rep.inclusive.pointCount == 7 && rep.exclusive.pointCount == 6, "inclusive 7 vs exclusive 6");
    check(
        rep.exclusive.extremeSpreadCenterMm < 1.5 && rep.inclusive.extremeSpreadCenterMm > 24.0,
        "ES shrinks dramatically when outlier is removed");
    check(
        rep.exclusive.meanRadiusMm < 0.5 && rep.inclusive.meanRadiusMm > 5.0,
        "Mean Radius shrinks dramatically when outlier is removed");
    check(rep.esCenterReductionPct > 90.0, "ES reduction percentage > 90%");
    check(rep.centroidShiftMm > 3.0, "centroid shift caused by outlier recorded");

    // Zero-MAD core: 4 identical points at (0, 0) + 1 flyer at (10, 0)
    DataPoint zeroMadFlyer = pt("zero-mad-flyer", 0, "10", "0");
    ClusterReport zeroMad =
        analyzeCluster(
            Arrays.asList(
                pt(0, "0", "0"),
                pt(0, "0", "0"),
                pt(0, "0", "0"),
                pt(0, "0", "0"),
                zeroMadFlyer),
            5.6896,
            Profile.WRABF_BR50,
            false);
    check(
        zeroMad.outliers.size() == 1 && zeroMad.outlierIds.contains("zero-mad-flyer"),
        "zero-MAD tight core + 1 flyer detected cleanly");

    // Clean balanced cluster with NO outliers
    ClusterReport clean =
        analyzeCluster(
            Arrays.asList(
                pt(0, "-2", "-1"),
                pt(0, "2", "-1"),
                pt(0, "-2", "1"),
                pt(0, "2", "1"),
                pt(0, "0", "2"),
                pt(0, "0", "-2"),
                pt(0, "1", "0"),
                pt(0, "-1", "0")),
            5.6896,
            Profile.WRABF_BR50,
            false);
    check(!clean.hasOutliers(), "balanced cluster triggers zero false-positive outliers");
    checkClose(
        clean.inclusive.extremeSpreadCenterMm,
        clean.exclusive.extremeSpreadCenterMm,
        1e-9,
        "inclusive == exclusive when no outliers");
  }

  private static void testBr50PerBullAndAggregatedAnalysis() {
    List<DataPoint> pts = new ArrayList<>();
    // Bull 0: 4 tight points (2x2 mm square centered at (0,0) -> ES center = sqrt(8) ≈ 2.8284)
    pts.add(pt(0, "-1", "-1"));
    pts.add(pt(0, "1", "-1"));
    pts.add(pt(0, "-1", "1"));
    pts.add(pt(0, "1", "1"));

    // Bull 1: 4 tight points + 1 flyer at (18, 0) -> outlier inside bull 1
    pts.add(pt(1, "0", "0"));
    pts.add(pt(1, "0.5", "0"));
    pts.add(pt(1, "0", "0.5"));
    pts.add(pt(1, "0.5", "0.5"));
    pts.add(pt("b1-flyer", 1, "18", "0"));

    // Bull 2: 4 tight points + 1 flyer at (-16, 0) -> recurring outlier in second bull!
    pts.add(pt(2, "0", "0"));
    pts.add(pt(2, "-0.5", "0"));
    pts.add(pt(2, "0", "-0.5"));
    pts.add(pt(2, "-0.5", "-0.5"));
    pts.add(pt("b2-flyer", 2, "-16", "0"));

    // Bull 3: 1 single point at (2, 0)
    pts.add(pt(3, "2", "0"));

    GeometryData data =
        new GeometryData(Profile.WRABF_BR50, EdgeMode.INWARD, BR50_DEFAULT_DIAMETER_MM, pts);
    SheetAnalysis sheet = analyzeSheet(data);

    check(sheet.bullsWithPoints == 4, "BR50 4 bulls with points");
    check(sheet.bullsWithSpread == 3, "BR50 3 bulls with >=2 points");
    check(sheet.bestClusterBullIndex == 0, "Bull 0 has smallest cluster");
    check(sheet.worstClusterBullIndex == 1, "Bull 1 has widest cluster");
    check(sheet.bullsWithOutliers == 2 && sheet.totalPerBullOutliers == 2, "2 outliers across 2 BR50 bulls");
    check(sheet.perBull.get(1).cluster.outlierIds.contains("b1-flyer"), "Bull 1 outlier identified");
    check(sheet.perBull.get(2).cluster.outlierIds.contains("b2-flyer"), "Bull 2 outlier identified");

    double expectedMeanEs =
        (sheet.perBull.get(0).cluster.inclusive.extremeSpreadCenterMm
                + sheet.perBull.get(1).cluster.inclusive.extremeSpreadCenterMm
                + sheet.perBull.get(2).cluster.inclusive.extremeSpreadCenterMm)
            / 3.0;
    checkClose(sheet.meanBullExtremeSpreadCenterMm, expectedMeanEs, 1e-9, "BR50 mean bull ES center");
    checkClose(
        sheet.meanBullExtremeSpreadEdgeMm,
        expectedMeanEs + BR50_DEFAULT_DIAMETER_MM.doubleValue(),
        1e-9,
        "BR50 mean bull ES edge");

    boolean foundRecurring = false;
    for (PatternFinding f : sheet.sheetFindings) {
      if (f.title.contains("Terugkerende uitschieters")) foundRecurring = true;
    }
    check(foundRecurring, "BR50 recurring cross-bull outlier pattern detected");
  }

  private static void testPatternDiagnosticsAndMultiSessionSummary() {
    // Strongly vertical cluster shifted to the right (+15 mm) on ISSF
    List<DataPoint> vertPts =
        Arrays.asList(
            pt(0, "14", "-20"),
            pt(0, "16", "-10"),
            pt(0, "15", "0"),
            pt(0, "14", "10"),
            pt(0, "16", "20"));
    GeometryData g1 =
        new GeometryData(Profile.ISSF_PRECISION, EdgeMode.INWARD, ISSF_DEFAULT_DIAMETER_MM, vertPts);
    SheetAnalysis a1 = analyzeSheet(g1);

    boolean foundVert = false;
    boolean foundShift = false;
    for (PatternFinding f : a1.sheetFindings) {
      if (f.title.contains("verticale spreiding")) foundVert = true;
      if (f.title.contains("Zwaartepunt wijkt af")) foundShift = true;
    }
    check(foundVert, "vertical spread dominance detected");
    check(foundShift, "centroid offset shift from (0,0) detected");

    Scores s1 = new Scores();
    syncToScores(s1, g1);
    Turn t1 = new Turn(Variant.ISSF).update(s1, 1000L);

    MultiSessionSummary summary = summarizeSessions(Collections.singletonList(t1));
    check(summary.sessionCount == 1 && summary.verticalDominantSessions == 1, "MultiSessionSummary aggregates vertical trend");
    checkClose(summary.meanCentroidOffsetMm, 15.0, 1e-6, "MultiSessionSummary centroid offset = 15 mm");
  }
}
