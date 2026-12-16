package org.scorelog.manual;

import java.math.BigDecimal;
import java.util.*;

/**
 * Exact 2D concentric ring scoring geometry for ISSF and WRABF BR50 layouts.
 *
 * <p>All ring-boundary decisions use exact {@link BigDecimal} squared Euclidean distances ({@code
 * x^2 + y^2} compared against {@code (R + b)^2} for inward gauging or {@code (R - b)^2} for outward
 * gauging). This eliminates IEEE-754 floating-point rounding drift and {@code sqrt} error on
 * tangent boundaries.
 */
final class TargetGeometry {
  private static final BigDecimal TWO = BigDecimal.valueOf(2);
  static final int BR50_BULLS = 25;
  static final BigDecimal BR50_HALF_BOX_MM = new BigDecimal("25");
  static final BigDecimal BR50_DEFAULT_DIAMETER_MM = new BigDecimal("5.6896");
  static final BigDecimal ISSF_DEFAULT_DIAMETER_MM = new BigDecimal("5.60");

  enum EdgeMode {
    INWARD("Binnenwaarts", "Puntcirkel raakt hogere ring (d ≤ R + r)"),
    OUTWARD("Buitenwaarts", "Puntcirkel volledig binnen ring (d + r ≤ R)");

    final String label;
    final String description;

    EdgeMode(String label, String description) {
      this.label = label;
      this.description = description;
    }
  }

  static final class Ring {
    final int value;
    final BigDecimal outerDiameterMm;
    final BigDecimal radiusMm;

    Ring(int value, String outerDiameterMm) {
      this.value = value;
      this.outerDiameterMm = new BigDecimal(outerDiameterMm).stripTrailingZeros();
      this.radiusMm = this.outerDiameterMm.divide(TWO);
    }
  }

  enum Profile {
    WRABF_BR50(
        Logbook.Variant.BR50,
        "WRABF BR50 · 25 sub-diagrammen",
        "BR50",
        BR50_BULLS,
        new BigDecimal("50"),
        new BigDecimal("50"),
        new BigDecimal("0.792"),
        null,
        BR50_DEFAULT_DIAMETER_MM,
        4,
        250,
        new Ring[] {
          new Ring(10, "6.350"),
          new Ring(9, "12.700"),
          new Ring(8, "19.050"),
          new Ring(7, "25.400"),
          new Ring(6, "31.750"),
          new Ring(5, "38.100"),
        }),
    ISSF_PRECISION(
        Logbook.Variant.ISSF,
        "ISSF Precision · 25/50 m",
        "ISSF Precision",
        1,
        new BigDecimal("550"),
        new BigDecimal("550"),
        new BigDecimal("25"),
        new BigDecimal("200"),
        ISSF_DEFAULT_DIAMETER_MM,
        0,
        0,
        new Ring[] {
          new Ring(10, "50"),
          new Ring(9, "100"),
          new Ring(8, "150"),
          new Ring(7, "200"),
          new Ring(6, "250"),
          new Ring(5, "300"),
          new Ring(4, "350"),
          new Ring(3, "400"),
          new Ring(2, "450"),
          new Ring(1, "500"),
        }),
    ISSF_RAPID(
        Logbook.Variant.ISSF,
        "ISSF Rapid Fire · 25 m",
        "ISSF Rapid Fire",
        1,
        new BigDecimal("550"),
        new BigDecimal("550"),
        new BigDecimal("50"),
        new BigDecimal("500"),
        ISSF_DEFAULT_DIAMETER_MM,
        0,
        0,
        new Ring[] {
          new Ring(10, "100"),
          new Ring(9, "180"),
          new Ring(8, "260"),
          new Ring(7, "340"),
          new Ring(6, "420"),
          new Ring(5, "500"),
        });

    final Logbook.Variant variant;
    final String title;
    final String shortName;
    final int bullCount;
    final BigDecimal diagramWidthMm;
    final BigDecimal diagramHeightMm;
    final BigDecimal halfWidthMm;
    final BigDecimal halfHeightMm;
    final BigDecimal innerTenDiameterMm;
    final BigDecimal innerTenRadiusMm;
    final BigDecimal blackDiameterMm;
    final BigDecimal defaultDiameterMm;
    final int boxFloorScore;
    final int fixedMaximum;
    final List<Ring> rings;
    final int maxRingValue;

    Profile(
        Logbook.Variant variant,
        String title,
        String shortName,
        int bullCount,
        BigDecimal diagramWidthMm,
        BigDecimal diagramHeightMm,
        BigDecimal innerTenDiameterMm,
        BigDecimal blackDiameterMm,
        BigDecimal defaultDiameterMm,
        int boxFloorScore,
        int fixedMaximum,
        Ring[] rings) {
      this.variant = variant;
      this.title = title;
      this.shortName = shortName;
      this.bullCount = bullCount;
      this.diagramWidthMm = diagramWidthMm;
      this.diagramHeightMm = diagramHeightMm;
      this.halfWidthMm = diagramWidthMm.divide(TWO);
      this.halfHeightMm = diagramHeightMm.divide(TWO);
      this.innerTenDiameterMm = innerTenDiameterMm;
      this.innerTenRadiusMm = innerTenDiameterMm == null ? null : innerTenDiameterMm.divide(TWO);
      this.blackDiameterMm = blackDiameterMm;
      this.defaultDiameterMm = defaultDiameterMm;
      this.boxFloorScore = boxFloorScore;
      this.fixedMaximum = fixedMaximum;
      this.rings = Collections.unmodifiableList(Arrays.asList(rings));
      this.maxRingValue = rings[0].value;
    }

    boolean isBr50() {
      return this == WRABF_BR50;
    }

    static Profile defaultFor(Logbook.Variant variant) {
      return variant == Logbook.Variant.BR50 ? WRABF_BR50 : ISSF_PRECISION;
    }
  }

  /**
   * One manually placed 2D coordinate point relative to the center (0, 0) of its diagram (or
   * sub-diagram for BR50). Positive X is right; positive Y is up.
   */
  static final class DataPoint {
    final String id;
    final int bullIndex;
    final BigDecimal xMm;
    final BigDecimal yMm;
    final boolean miss;

    DataPoint(String id, int bullIndex, BigDecimal xMm, BigDecimal yMm, boolean miss) {
      if (id == null || id.trim().isEmpty()) throw new IllegalArgumentException("Ongeldig punt-ID");
      if (bullIndex < 0) throw new IllegalArgumentException("Ongeldig vaknummer");
      if (xMm == null || yMm == null) throw new IllegalArgumentException("Coördinaten vereist");
      this.id = id;
      this.bullIndex = bullIndex;
      this.xMm = normalize(xMm);
      this.yMm = normalize(yMm);
      this.miss = miss;
    }

    static DataPoint create(int bullIndex, BigDecimal xMm, BigDecimal yMm, boolean miss) {
      return new DataPoint(UUID.randomUUID().toString(), bullIndex, xMm, yMm, miss);
    }

    double xDouble() {
      return xMm.doubleValue();
    }

    double yDouble() {
      return yMm.doubleValue();
    }

    boolean sameAs(DataPoint other) {
      if (other == null) return false;
      return id.equals(other.id)
          && bullIndex == other.bullIndex
          && miss == other.miss
          && xMm.compareTo(other.xMm) == 0
          && yMm.compareTo(other.yMm) == 0;
    }
  }

  /** Mutable-safe container for a session's 2D diagram configuration and manually placed points. */
  static final class GeometryData {
    final Profile profile;
    final EdgeMode edgeMode;
    final BigDecimal pointDiameterMm;
    final List<DataPoint> points;

    GeometryData(
        Profile profile, EdgeMode edgeMode, BigDecimal pointDiameterMm, List<DataPoint> points) {
      if (profile == null || edgeMode == null)
        throw new IllegalArgumentException("Profiel en randdetectie vereist");
      if (pointDiameterMm == null || pointDiameterMm.signum() <= 0)
        throw new IllegalArgumentException("Puntdiameter moet groter dan 0 zijn");
      this.profile = profile;
      this.edgeMode = edgeMode;
      this.pointDiameterMm = normalize(pointDiameterMm);
      List<DataPoint> copy = new ArrayList<>();
      if (points != null) {
        for (DataPoint p : points) {
          if (p.bullIndex < 0 || p.bullIndex >= profile.bullCount)
            throw new IllegalArgumentException("Vaknummer buiten bereik");
          copy.add(p);
        }
      }
      this.points = Collections.unmodifiableList(copy);
    }

    static GeometryData empty(Logbook.Variant variant) {
      Profile p = Profile.defaultFor(variant);
      return new GeometryData(p, EdgeMode.INWARD, p.defaultDiameterMm, Collections.emptyList());
    }

    boolean hasPoints() {
      return !points.isEmpty();
    }

    GeometryData withProfile(Profile next) {
      return new GeometryData(next, edgeMode, next.defaultDiameterMm, Collections.emptyList());
    }

    GeometryData withEdgeMode(EdgeMode next) {
      return new GeometryData(profile, next, pointDiameterMm, points);
    }

    GeometryData withPointDiameter(BigDecimal next) {
      return new GeometryData(profile, edgeMode, next, points);
    }

    GeometryData withPoints(List<DataPoint> next) {
      return new GeometryData(profile, edgeMode, pointDiameterMm, next);
    }

    GeometryData copy() {
      return new GeometryData(profile, edgeMode, pointDiameterMm, points);
    }

    boolean sameAs(GeometryData other) {
      if (other == null) return false;
      if (profile != other.profile
          || edgeMode != other.edgeMode
          || pointDiameterMm.compareTo(other.pointDiameterMm) != 0
          || points.size() != other.points.size()) return false;
      for (int i = 0; i < points.size(); i++) {
        if (!points.get(i).sameAs(other.points.get(i))) return false;
      }
      return true;
    }
  }

  /** Exact boundary and score evaluation for one data point. */
  static final class PointScore {
    final DataPoint point;
    final int rawScore;
    final int countedScore;
    final boolean rawInnerTen;
    final boolean countedInnerTen;
    final boolean counted;
    final boolean duplicateIgnored;
    final boolean insideScoringBox;
    final BigDecimal distanceSqMm;
    final double distanceMm;
    final int nearestRingValue;
    final boolean nearestIsInnerTen;
    final double nearestEdgeDeltaMm;
    final boolean exactTangent;
    final boolean edgeAffected;

    PointScore(
        DataPoint point,
        int rawScore,
        int countedScore,
        boolean rawInnerTen,
        boolean countedInnerTen,
        boolean counted,
        boolean duplicateIgnored,
        boolean insideScoringBox,
        BigDecimal distanceSqMm,
        double distanceMm,
        int nearestRingValue,
        boolean nearestIsInnerTen,
        double nearestEdgeDeltaMm,
        boolean exactTangent,
        boolean edgeAffected) {
      this.point = point;
      this.rawScore = rawScore;
      this.countedScore = countedScore;
      this.rawInnerTen = rawInnerTen;
      this.countedInnerTen = countedInnerTen;
      this.counted = counted;
      this.duplicateIgnored = duplicateIgnored;
      this.insideScoringBox = insideScoringBox;
      this.distanceSqMm = distanceSqMm;
      this.distanceMm = distanceMm;
      this.nearestRingValue = nearestRingValue;
      this.nearestIsInnerTen = nearestIsInnerTen;
      this.nearestEdgeDeltaMm = nearestEdgeDeltaMm;
      this.exactTangent = exactTangent;
      this.edgeAffected = edgeAffected;
    }

    PointScore withDisposition(int countedScore, boolean countedInnerTen, boolean counted) {
      return new PointScore(
          point,
          rawScore,
          countedScore,
          rawInnerTen,
          countedInnerTen,
          counted,
          !counted,
          insideScoringBox,
          distanceSqMm,
          distanceMm,
          nearestRingValue,
          nearestIsInnerTen,
          nearestEdgeDeltaMm,
          exactTangent,
          edgeAffected);
    }

    String shortScore() {
      if (point.miss) return "Misser (0)";
      return rawInnerTen ? rawScore + "X" : String.valueOf(rawScore);
    }
  }

  /** Scoring result for one individual sub-diagram (bull 0..24 for BR50, or 0 for ISSF). */
  static final class BullScore {
    final int bullIndex;
    final List<PointScore> pointScores;
    final Integer countedScore;
    final boolean countedInnerTen;
    final String countedPointId;
    final int duplicateCount;
    final int missCount;

    BullScore(
        int bullIndex,
        List<PointScore> pointScores,
        Integer countedScore,
        boolean countedInnerTen,
        String countedPointId,
        int duplicateCount,
        int missCount) {
      this.bullIndex = bullIndex;
      this.pointScores = Collections.unmodifiableList(pointScores);
      this.countedScore = countedScore;
      this.countedInnerTen = countedInnerTen;
      this.countedPointId = countedPointId;
      this.duplicateCount = duplicateCount;
      this.missCount = missCount;
    }

    boolean isFilled() {
      return !pointScores.isEmpty();
    }

    int nonMissCount() {
      return pointScores.size() - missCount;
    }
  }

  /** Complete scoring output for an ISSF target or a 25-bull BR50 sheet. */
  static final class SheetScore {
    final Profile profile;
    final EdgeMode edgeMode;
    final BigDecimal pointDiameterMm;
    final int total;
    final int maximum;
    final int innerTenCount;
    final int totalPoints;
    final int countedPoints;
    final int duplicatePoints;
    final int missCount;
    final int filledBulls;
    final int openBulls;
    final int edgeAffectedCount;
    final List<PointScore> allPointScores;
    final List<BullScore> bullScores;

    SheetScore(
        Profile profile,
        EdgeMode edgeMode,
        BigDecimal pointDiameterMm,
        int total,
        int maximum,
        int innerTenCount,
        int totalPoints,
        int countedPoints,
        int duplicatePoints,
        int missCount,
        int filledBulls,
        int openBulls,
        int edgeAffectedCount,
        List<PointScore> allPointScores,
        List<BullScore> bullScores) {
      this.profile = profile;
      this.edgeMode = edgeMode;
      this.pointDiameterMm = pointDiameterMm;
      this.total = total;
      this.maximum = maximum;
      this.innerTenCount = innerTenCount;
      this.totalPoints = totalPoints;
      this.countedPoints = countedPoints;
      this.duplicatePoints = duplicatePoints;
      this.missCount = missCount;
      this.filledBulls = filledBulls;
      this.openBulls = openBulls;
      this.edgeAffectedCount = edgeAffectedCount;
      this.allPointScores = Collections.unmodifiableList(allPointScores);
      this.bullScores = Collections.unmodifiableList(bullScores);
    }

    boolean isComplete() {
      return profile.isBr50() ? filledBulls == profile.bullCount : totalPoints > 0;
    }
  }

  /**
   * Parses a signed decimal coordinate in millimetres (accepts comma or dot, up to 4 decimals).
   * Never converts through binary float/double.
   */
  static BigDecimal parseSignedMm(String raw) {
    if (raw == null || raw.trim().isEmpty())
      throw new IllegalArgumentException("Vul een waarde in.");
    String s = raw.trim().replace(',', '.');
    if (!s.matches("[-+]?[0-9]{1,4}(?:[.][0-9]{1,4})?"))
      throw new IllegalArgumentException("Gebruik een geldig getal (bv. -3,25 of 12,5).");
    return normalize(new BigDecimal(s));
  }

  /** Parses a strictly positive point diameter in millimetres (up to 4 decimals). */
  static BigDecimal parseDiameterMm(String raw) {
    BigDecimal value = parseSignedMm(raw);
    if (value.signum() <= 0 || value.compareTo(new BigDecimal("50")) > 0)
      throw new IllegalArgumentException("Puntdiameter moet tussen 0 en 50 mm liggen.");
    return value;
  }

  static BigDecimal normalize(BigDecimal value) {
    BigDecimal stripped = value.stripTrailingZeros();
    return stripped.signum() == 0 ? BigDecimal.ZERO : stripped;
  }

  static String formatExact(BigDecimal value) {
    return normalize(value).toPlainString().replace('.', ',');
  }

  static String formatFixed(double value, int decimals) {
    if (!Double.isFinite(value)) return "–";
    double clean = Math.abs(value) < Math.pow(10, -(decimals + 1)) ? 0.0 : value;
    return String.format(Locale.US, "%." + decimals + "f", clean).replace('.', ',');
  }

  static String formatSigned(double value, int decimals) {
    if (!Double.isFinite(value)) return "–";
    double threshold = Math.pow(10, -(decimals + 1));
    if (Math.abs(value) < threshold) return formatFixed(0.0, decimals);
    return (value > 0 ? "+" : "−") + formatFixed(Math.abs(value), decimals);
  }

  /**
   * Exact squared-distance comparison for a circular boundary with radius {@code ringRadiusMm} and
   * point-circle radius {@code pointRadiusMm}.
   *
   * <ul>
   *   <li>{@link EdgeMode#INWARD}: point circle touches or enters ring from outside iff {@code d -
   *       b <= R} ⇔ {@code d <= R + b} ⇔ {@code x^2 + y^2 <= (R + b)^2}.
   *   <li>{@link EdgeMode#OUTWARD}: point circle remains wholly within ring without touching or
   *       crossing outward iff {@code d + b <= R} ⇔ {@code R >= b && x^2 + y^2 <= (R - b)^2}.
   * </ul>
   */
  static boolean qualifiesForRing(
      BigDecimal distanceSqMm, BigDecimal ringRadiusMm, BigDecimal pointRadiusMm, EdgeMode mode) {
    if (mode == EdgeMode.INWARD) {
      BigDecimal threshold = ringRadiusMm.add(pointRadiusMm);
      return distanceSqMm.compareTo(threshold.multiply(threshold)) <= 0;
    } else {
      BigDecimal threshold = ringRadiusMm.subtract(pointRadiusMm);
      if (threshold.signum() < 0) return false;
      return distanceSqMm.compareTo(threshold.multiply(threshold)) <= 0;
    }
  }

  /**
   * Exact squared-distance comparison for the inner-ten (X) circle.
   *
   * <p>When {@code mode == EdgeMode.OUTWARD} and the X-circle is a center dot smaller than the
   * projectile (such as WRABF BR50's 0.792 mm center dot vs. 5.6896 mm gauge), the outward rule
   * requires the point circle to completely cover (obliterate) the dot: {@code d + R_x <= b} ⇔
   * {@code x^2 + y^2 <= (b - R_x)^2}. When {@code R_x >= b} (such as ISSF's 25 mm or 50 mm X-ring),
   * it uses the standard outward containment condition {@code d + b <= R_x}.
   */
  static boolean qualifiesForInnerTen(
      BigDecimal distanceSqMm,
      BigDecimal innerTenRadiusMm,
      BigDecimal pointRadiusMm,
      EdgeMode mode) {
    if (innerTenRadiusMm == null) return false;
    if (mode == EdgeMode.INWARD) {
      BigDecimal threshold = innerTenRadiusMm.add(pointRadiusMm);
      return distanceSqMm.compareTo(threshold.multiply(threshold)) <= 0;
    } else {
      BigDecimal threshold =
          innerTenRadiusMm.compareTo(pointRadiusMm) >= 0
              ? innerTenRadiusMm.subtract(pointRadiusMm)
              : pointRadiusMm.subtract(innerTenRadiusMm);
      return distanceSqMm.compareTo(threshold.multiply(threshold)) <= 0;
    }
  }

  /** Evaluates one manually placed point against a profile using exact decimal arithmetic. */
  static PointScore evaluatePoint(
      Profile profile, EdgeMode mode, BigDecimal pointDiameterMm, DataPoint point) {
    if (pointDiameterMm == null || pointDiameterMm.signum() <= 0)
      throw new IllegalArgumentException("Puntdiameter moet positief zijn");
    BigDecimal d2 = point.xMm.multiply(point.xMm).add(point.yMm.multiply(point.yMm));
    double d = Math.hypot(point.xDouble(), point.yDouble());
    boolean insideBox =
        point.xMm.abs().compareTo(profile.halfWidthMm) <= 0
            && point.yMm.abs().compareTo(profile.halfHeightMm) <= 0;

    if (point.miss) {
      return new PointScore(
          point, 0, 0, false, false, true, false, insideBox, d2, d, 0, false, Double.NaN, false,
          false);
    }

    BigDecimal pointRadius = pointDiameterMm.divide(TWO);
    int score = 0;
    int centerOnlyScore = 0;
    double nearestAbsDelta = Double.POSITIVE_INFINITY;
    double nearestSignedDelta = Double.NaN;
    int nearestRingVal = 0;
    boolean nearestIsX = false;
    boolean exactTangent = false;

    for (Ring ring : profile.rings) {
      if (score == 0 && qualifiesForRing(d2, ring.radiusMm, pointRadius, mode)) {
        score = ring.value;
      }
      if (centerOnlyScore == 0 && d2.compareTo(ring.radiusMm.multiply(ring.radiusMm)) <= 0) {
        centerOnlyScore = ring.value;
      }

      BigDecimal threshold =
          mode == EdgeMode.INWARD
              ? ring.radiusMm.add(pointRadius)
              : ring.radiusMm.subtract(pointRadius);
      if (threshold.signum() >= 0) {
        if (d2.compareTo(threshold.multiply(threshold)) == 0) {
          exactTangent = true;
        }
        double signedDelta = d - threshold.doubleValue();
        double absDelta = Math.abs(signedDelta);
        if (absDelta < nearestAbsDelta) {
          nearestAbsDelta = absDelta;
          nearestSignedDelta = signedDelta;
          nearestRingVal = ring.value;
          nearestIsX = false;
        }
      }
    }

    // BR50 4-point zone: any impact inside the 50x50 mm sub-diagram outside ring 5 scores 4.
    if (score == 0 && profile.boxFloorScore > 0 && insideBox) {
      score = profile.boxFloorScore;
    }
    if (centerOnlyScore == 0 && profile.boxFloorScore > 0 && insideBox) {
      centerOnlyScore = profile.boxFloorScore;
    }

    boolean isInnerTen = false;
    if (profile.innerTenRadiusMm != null) {
      isInnerTen =
          score == profile.maxRingValue
              && qualifiesForInnerTen(d2, profile.innerTenRadiusMm, pointRadius, mode);
      BigDecimal xThreshold =
          mode == EdgeMode.INWARD
              ? profile.innerTenRadiusMm.add(pointRadius)
              : profile.innerTenRadiusMm.compareTo(pointRadius) >= 0
                  ? profile.innerTenRadiusMm.subtract(pointRadius)
                  : pointRadius.subtract(profile.innerTenRadiusMm);
      if (d2.compareTo(xThreshold.multiply(xThreshold)) == 0) {
        exactTangent = true;
      }
      double signedDelta = d - xThreshold.doubleValue();
      double absDelta = Math.abs(signedDelta);
      if (absDelta < nearestAbsDelta) {
        nearestAbsDelta = absDelta;
        nearestSignedDelta = signedDelta;
        nearestRingVal = profile.maxRingValue;
        nearestIsX = true;
      }
    }

    boolean edgeAffected = (score != centerOnlyScore) || exactTangent;
    return new PointScore(
        point,
        score,
        score,
        isInnerTen,
        isInnerTen,
        true,
        false,
        insideBox,
        d2,
        d,
        nearestRingVal,
        nearestIsX,
        nearestSignedDelta,
        exactTangent,
        edgeAffected);
  }

  /**
   * Scores an entire ISSF diagram or BR50 25-sub-diagram sheet.
   *
   * <p>For BR50: each of the 25 sub-diagrams is scored independently; when multiple points are
   * recorded in the same sub-diagram, the lowest score counts (plain 10 is lower than 10X), with no
   * excess-shot penalty, and total maximum is fixed at 250. For ISSF: all points sum directly and
   * maximum equals {@code 10 * pointCount}.
   */
  static SheetScore scoreSheet(GeometryData data) {
    Profile profile = data.profile;
    List<List<PointScore>> byBull = new ArrayList<>(profile.bullCount);
    for (int b = 0; b < profile.bullCount; b++) byBull.add(new ArrayList<>());

    Map<String, PointScore> finalById = new LinkedHashMap<>();
    int missCount = 0;
    int edgeAffectedCount = 0;
    for (DataPoint p : data.points) {
      PointScore eval = evaluatePoint(profile, data.edgeMode, data.pointDiameterMm, p);
      if (p.miss) missCount++;
      if (eval.edgeAffected) edgeAffectedCount++;
      byBull.get(p.bullIndex).add(eval);
      finalById.put(p.id, eval);
    }

    List<BullScore> bullScores = new ArrayList<>(profile.bullCount);
    int total = 0;
    int innerTenCount = 0;
    int countedPoints = 0;
    int duplicatePoints = 0;
    int filledBulls = 0;

    if (profile.isBr50()) {
      for (int b = 0; b < profile.bullCount; b++) {
        List<PointScore> list = byBull.get(b);
        if (list.isEmpty()) {
          bullScores.add(new BullScore(b, Collections.emptyList(), null, false, null, 0, 0));
          continue;
        }
        filledBulls++;
        // Lowest score counts; on a tie, non-X is worse than X.
        int winnerIdx = 0;
        for (int i = 1; i < list.size(); i++) {
          PointScore cand = list.get(i);
          PointScore cur = list.get(winnerIdx);
          int cmp = Integer.compare(cand.rawScore, cur.rawScore);
          if (cmp < 0 || (cmp == 0 && !cand.rawInnerTen && cur.rawInnerTen)) {
            winnerIdx = i;
          }
        }
        List<PointScore> resolved = new ArrayList<>(list.size());
        int bullMisses = 0;
        PointScore winner = null;
        for (int i = 0; i < list.size(); i++) {
          PointScore raw = list.get(i);
          if (raw.point.miss) bullMisses++;
          boolean isWinner = (i == winnerIdx);
          PointScore disp =
              raw.withDisposition(
                  isWinner ? raw.rawScore : 0, isWinner && raw.rawInnerTen, isWinner);
          resolved.add(disp);
          finalById.put(raw.point.id, disp);
          if (isWinner) winner = disp;
        }
        total += winner.countedScore;
        if (winner.countedInnerTen) innerTenCount++;
        countedPoints++;
        int dups = list.size() - 1;
        duplicatePoints += dups;
        bullScores.add(
            new BullScore(
                b,
                resolved,
                winner.countedScore,
                winner.countedInnerTen,
                winner.point.id,
                dups,
                bullMisses));
      }
      List<PointScore> ordered = new ArrayList<>(data.points.size());
      for (DataPoint p : data.points) ordered.add(finalById.get(p.id));
      return new SheetScore(
          profile,
          data.edgeMode,
          data.pointDiameterMm,
          total,
          profile.fixedMaximum,
          innerTenCount,
          data.points.size(),
          countedPoints,
          duplicatePoints,
          missCount,
          filledBulls,
          profile.bullCount - filledBulls,
          edgeAffectedCount,
          ordered,
          bullScores);
    } else {
      List<PointScore> list = byBull.get(0);
      int bullMisses = 0;
      for (PointScore ps : list) {
        if (ps.point.miss) bullMisses++;
        total += ps.countedScore;
        if (ps.countedInnerTen) innerTenCount++;
        countedPoints++;
      }
      if (!list.isEmpty()) filledBulls = 1;
      bullScores.add(
          new BullScore(
              0,
              list,
              list.isEmpty() ? null : total,
              innerTenCount > 0,
              list.isEmpty() ? null : list.get(0).point.id,
              0,
              bullMisses));
      return new SheetScore(
          profile,
          data.edgeMode,
          data.pointDiameterMm,
          total,
          data.points.size() * profile.maxRingValue,
          innerTenCount,
          data.points.size(),
          countedPoints,
          0,
          missCount,
          filledBulls,
          1 - filledBulls,
          edgeAffectedCount,
          list,
          bullScores);
    }
  }

  /** Synchronizes calculated 2D sheet scores into {@link Logbook.Scores} fields. */
  static void syncToScores(Logbook.Scores scores, GeometryData geometry) {
    if (geometry == null || !geometry.hasPoints()) {
      scores.geometry = null;
      scores.total = null;
      scores.maximum = null;
      Arrays.fill(scores.boxes, null);
      return;
    }
    scores.geometry = geometry.copy();
    SheetScore result = scoreSheet(geometry);
    if (geometry.profile.isBr50()) {
      for (int i = 0; i < Logbook.CELLS; i++) {
        Integer cell = result.bullScores.get(i).countedScore;
        scores.boxes[i] = cell == null ? null : String.valueOf(cell);
      }
      scores.maximum = String.valueOf(result.maximum);
      scores.total = null;
    } else {
      Arrays.fill(scores.boxes, null);
      scores.total = String.valueOf(result.total);
      scores.maximum = result.maximum > 0 ? String.valueOf(result.maximum) : null;
    }
  }

  private TargetGeometry() {}
}
