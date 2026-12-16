package org.scorelog.manual;

import static org.scorelog.manual.ClusterAnalyzer.*;
import static org.scorelog.manual.TargetGeometry.*;
import static org.scorelog.manual.Ui.*;

import android.view.Gravity;
import android.view.View;
import android.widget.*;
import java.util.*;

/**
 * Renders the full statistical 2D cluster analysis UI for both ISSF (single diagram) and BR50
 * (aggregated sheet overview + per-sub-diagram breakdown).
 */
final class ClusterPanel {
  private static final int OK_BG = 0xffe4f5ed;
  private static final int WARN_BG = 0xfffff0d8;
  private static final int RED_BG = 0xfffce8e4;

  static void render(MainActivity a, LinearLayout parent, SheetAnalysis analysis) {
    Ui ui = a.ui;
    boolean isBr50 = analysis.geometry.profile.isBr50();

    ui.gap(parent, 14);
    TextView header = ui.line(parent, ui.title("2D-clusteranalyse"));
    header.setTextSize(19);
    ui.gap(parent, 3);
    ui.line(
        parent,
        ui.label(
            analysis.geometry.profile.shortName
                + " · "
                + analysis.geometry.edgeMode.label
                + " · puntdiameter "
                + formatExact(analysis.geometry.pointDiameterMm)
                + " mm",
            13,
            SUB,
            false));
    ui.gap(parent, 10);

    // Actionable attention patterns right at top so issues are spotted immediately
    if (!analysis.sheetFindings.isEmpty()) {
      renderFindings(ui, parent, analysis.sheetFindings);
      ui.gap(parent, 10);
    }

    if (isBr50) {
      renderBr50Section(a, ui, parent, analysis);
    } else {
      renderClusterReportCards(a, ui, parent, analysis.overall, analysis.geometry.profile, false);
    }
  }

  private static void renderBr50Section(
      MainActivity a, Ui ui, LinearLayout parent, SheetAnalysis analysis) {
    // Mode switcher: Aggregated full sheet vs. Individual sub-diagrams
    LinearLayout tabs = ui.line(parent, ui.row());
    ui.card(tabs, 0xffe6ebe6, 14, 0);
    ui.pad(tabs, 3, 3, 3);

    LinearLayout content = ui.line(parent, ui.col());
    final boolean[] showPerBull = {false};
    final int[] selectedBull = {firstFilledBull(analysis)};

    TextView[] tabButtons = new TextView[2];
    Runnable redraw =
        () -> {
          styleTab(ui, tabButtons[0], !showPerBull[0]);
          styleTab(ui, tabButtons[1], showPerBull[0]);
          content.removeAllViews();
          ui.gap(content, 10);
          if (!showPerBull[0]) {
            renderBr50Aggregate(a, ui, content, analysis);
          } else {
            renderBr50PerBull(a, ui, content, analysis, selectedBull);
          }
        };

    tabButtons[0] =
        ui.add(
            tabs,
            ui.btn(
                "Volledig vel (geaggregeerd)",
                null,
                TEAL,
                WHITE,
                () -> {
                  if (showPerBull[0]) {
                    showPerBull[0] = false;
                    redraw.run();
                  }
                }),
            0,
            44,
            1);
    tabButtons[0].setTextSize(13);

    tabButtons[1] =
        ui.add(
            tabs,
            ui.btn(
                "Per sub-diagram (" + analysis.bullsWithPoints + "/25)",
                null,
                0,
                INK,
                () -> {
                  if (!showPerBull[0]) {
                    showPerBull[0] = true;
                    redraw.run();
                  }
                }),
            0,
            44,
            1);
    tabButtons[1].setTextSize(13);

    redraw.run();
  }

  private static void styleTab(Ui ui, TextView btn, boolean active) {
    ui.ripple(btn, active ? TEAL : 0, 11, 0);
    btn.setTextColor(active ? WHITE : INK);
    btn.setSelected(active);
  }

  private static int firstFilledBull(SheetAnalysis analysis) {
    for (BullClusterSummary b : analysis.perBull) {
      if (b.pointCount() > 0) return b.bullIndex;
    }
    return 0;
  }

  private static void renderBr50Aggregate(
      MainActivity a, Ui ui, LinearLayout parent, SheetAnalysis analysis) {
    // 1. Aggregated across individual sub-diagrams card
    LinearLayout aggCard = card(ui, parent);
    ui.line(aggCard, ui.label("Geaggregeerd over alle sub-diagrammen", 16, INK, true));
    ui.gap(aggCard, 4);
    ui.line(
        aggCard,
        ui.label(
            analysis.bullsWithPoints
                + " van 25 vakken met coördinaten · "
                + analysis.overall.inclusive.pointCount
                + " punten totaal"
                + (analysis.score.missCount > 0
                    ? " · " + analysis.score.missCount + " misser(s)"
                    : ""),
            13,
            SUB,
            false));
    ui.gap(aggCard, 10);

    if (analysis.bullsWithSpread > 0) {
      LinearLayout row1 = ui.line(aggCard, ui.row());
      metricTile(
          ui,
          row1,
          "Gem. clustergrootte (hart)",
          formatFixed(analysis.meanBullExtremeSpreadCenterMm, 2) + " mm",
          TEAL);
      ui.gap(row1, 8);
      metricTile(
          ui,
          row1,
          "Gem. clustergrootte (incl. Ø)",
          formatFixed(analysis.meanBullExtremeSpreadEdgeMm, 2) + " mm",
          INK);
      ui.gap(aggCard, 8);

      LinearLayout row2 = ui.line(aggCard, ui.row());
      metricTile(
          ui,
          row2,
          "Gem. Mean Radius / vak",
          formatFixed(analysis.meanBullMeanRadiusMm, 2) + " mm",
          INK);
      ui.gap(row2, 8);
      metricTile(
          ui,
          row2,
          "Vakken met cluster (≥2)",
          analysis.bullsWithSpread + " / " + analysis.bullsWithPoints,
          SUB);

      if (analysis.bestClusterBullIndex >= 0 && analysis.worstClusterBullIndex >= 0) {
        ui.gap(aggCard, 8);
        ui.line(
            aggCard,
            ui.label(
                "Compactste vak: vak "
                    + (analysis.bestClusterBullIndex + 1)
                    + " (ES "
                    + formatFixed(analysis.minBullExtremeSpreadCenterMm, 2)
                    + " mm) · Breedste vak: vak "
                    + (analysis.worstClusterBullIndex + 1)
                    + " (ES "
                    + formatFixed(analysis.maxBullExtremeSpreadCenterMm, 2)
                    + " mm)",
                13,
                SUB,
                false));
      }
      if (analysis.totalPerBullOutliers > 0) {
        ui.gap(aggCard, 4);
        ui.line(
            aggCard,
            ui.label(
                "Uitschieters binnen sub-diagrammen: "
                    + analysis.totalPerBullOutliers
                    + " in "
                    + analysis.bullsWithOutliers
                    + " vak(ken)",
                13,
                RED,
                true));
      }
    } else {
      LinearLayout row = ui.line(aggCard, ui.row());
      metricTile(
          ui,
          row,
          "Gem. afstand tot (0, 0) / vak",
          formatFixed(analysis.meanBullCentroidOffsetMm, 2) + " mm",
          TEAL);
      ui.gap(row, 8);
      metricTile(
          ui,
          row,
          "Ingevulde vakken",
          analysis.bullsWithPoints + " / 25",
          INK);
      ui.gap(aggCard, 6);
      ui.line(
          aggCard,
          ui.label(
              "Met 1 punt per vak berekent de gecombineerde vel-cluster hieronder alle "
                  + analysis.overall.inclusive.pointCount
                  + " punten over elkaar gelegd rond (0, 0). Plaats ≥2 punten in een vak om ook"
                  + " clustergrootte per individueel vak te middelen.",
              12,
              SUB,
              false));
    }

    ui.gap(parent, 10);
    ui.line(parent, ui.tag("GECOMBINEERDE VEL-CLUSTER (ALLE VAKKEN ROND 0,0)", SUB));
    ui.gap(parent, 6);
    renderClusterReportCards(a, ui, parent, analysis.overall, analysis.geometry.profile, true);
  }

  private static void renderBr50PerBull(
      MainActivity a,
      Ui ui,
      LinearLayout parent,
      SheetAnalysis analysis,
      int[] selectedBull) {
    // 5x5 mini selector showing every sub-diagram's score + cluster indicator
    LinearLayout gridCard = card(ui, parent);
    ui.line(gridCard, ui.label("Kies een sub-diagram (1–25)", 15, INK, true));
    ui.gap(gridCard, 8);

    LinearLayout detailHost = ui.line(parent, ui.col());
    LinearLayout gridHost = ui.line(gridCard, ui.col());

    Runnable[] renderBoth = new Runnable[1];
    renderBoth[0] =
        () -> {
          gridHost.removeAllViews();
          for (int r = 0; r < 5; r++) {
            LinearLayout row = ui.line(gridHost, ui.row());
            for (int c = 0; c < 5; c++) {
              int idx = r * 5 + c;
              if (c > 0) ui.gap(row, 4);
              BullClusterSummary b = analysis.perBull.get(idx);
              boolean sel = idx == selectedBull[0];
              LinearLayout cell = ui.flex(row, ui.col());
              int bg =
                  b.pointCount() == 0
                      ? BoxTable.OPEN
                      : b.cluster.hasOutliers() ? RED_BG : sel ? PALE : BoxTable.TINT;
              ui.ripple(cell, bg, 9, sel ? TEAL : LINE);
              ui.pad(cell, 3, 4, 4);
              cell.setMinimumHeight(ui.dp(50));
              cell.setOnClickListener(
                  v -> {
                    selectedBull[0] = idx;
                    renderBoth[0].run();
                  });
              ui.line(cell, ui.centered(String.valueOf(idx + 1), 10, SUB, true));
              String topTxt =
                  !b.bullScore.isFilled()
                      ? "–"
                      : b.bullScore.countedInnerTen
                          ? b.bullScore.countedScore + "X"
                          : String.valueOf(b.bullScore.countedScore);
              ui.line(
                  cell,
                  ui.centered(topTxt, 14, b.bullScore.isFilled() ? TEAL : SUB, true));
              String subTxt =
                  b.hasSpread()
                      ? formatFixed(b.cluster.inclusive.extremeSpreadCenterMm, 1)
                      : b.pointCount() == 1
                          ? "r=" + formatFixed(b.cluster.inclusive.centroidOffsetMm, 1)
                          : "";
              if (!subTxt.isEmpty()) ui.line(cell, ui.centered(subTxt, 9, SUB, false));
            }
            ui.gap(gridHost, 4);
          }

          detailHost.removeAllViews();
          ui.gap(detailHost, 10);
          BullClusterSummary chosen = analysis.perBull.get(selectedBull[0]);
          LinearLayout hdr = card(ui, detailHost);
          String bullTitle = "Sub-diagram vak " + (chosen.bullIndex + 1);
          String scoreLabel =
              !chosen.bullScore.isFilled()
                  ? "Open · geen punten"
                  : "Score "
                      + (chosen.bullScore.countedInnerTen
                          ? chosen.bullScore.countedScore + "X"
                          : chosen.bullScore.countedScore)
                      + " · "
                      + chosen.pointCount()
                      + (chosen.pointCount() == 1 ? " punt" : " punten")
                      + (chosen.bullScore.duplicateCount > 0
                          ? " (laagste telt)"
                          : "");
          ui.line(hdr, ui.label(bullTitle, 17, INK, true));
          ui.line(hdr, ui.label(scoreLabel, 14, TEAL, true));

          if (chosen.pointCount() > 0) {
            ui.gap(detailHost, 8);
            if (!chosen.cluster.findings.isEmpty()) {
              renderFindings(ui, detailHost, chosen.cluster.findings);
              ui.gap(detailHost, 8);
            }
            renderClusterReportCards(
                a, ui, detailHost, chosen.cluster, analysis.geometry.profile, false);
          }
        };

    renderBoth[0].run();
  }

  private static void renderClusterReportCards(
      MainActivity a,
      Ui ui,
      LinearLayout parent,
      ClusterReport report,
      Profile profile,
      boolean includeBullInOutlier) {
    if (report.points.isEmpty()) {
      LinearLayout empty = card(ui, parent);
      ui.line(
          empty,
          ui.label(
              "Nog geen niet-misser (x, y)-coördinaten om een cluster op te berekenen.",
              14,
              SUB,
              false));
      return;
    }

    // 1. Visual 2D Cluster Plot
    ui.line(parent, new ClusterPlotView(a, report, profile));
    ui.gap(parent, 10);

    ClusterStats inc = report.inclusive;
    ClusterStats ex = report.exclusive;

    // 2. Extreme Spread & Mean Radius card (Inclusive vs Exclusive of outliers)
    LinearLayout spreadCard = card(ui, parent);
    ui.line(spreadCard, ui.label("Compactheid & spreiding", 16, INK, true));
    ui.gap(spreadCard, 6);

    if (!inc.hasSpread()) {
      ui.line(
          spreadCard,
          ui.label(
              "1 punt geplaatst op ("
                  + formatSigned(inc.centroidXMm, 2)
                  + "; "
                  + formatSigned(inc.centroidYMm, 2)
                  + ") mm · afstand tot (0, 0): "
                  + formatFixed(inc.centroidOffsetMm, 2)
                  + " mm · puntdiameter "
                  + formatFixed(inc.pointDiameterMm, 2)
                  + " mm.",
              14,
              INK,
              false));
    } else if (report.hasOutliers()) {
      // Comparison table: Inclusief vs Exclusief outliers
      LinearLayout hdrRow = ui.line(spreadCard, ui.row());
      ui.flex(hdrRow, ui.label("Metriek", 12, SUB, true));
      TextView hInc = ui.add(hdrRow, ui.label("Incl. (" + inc.pointCount + ")", 12, SUB, true), 86, WRAP);
      hInc.setGravity(Gravity.END);
      TextView hEx = ui.add(hdrRow, ui.label("Excl. (" + ex.pointCount + ")", 12, TEAL, true), 86, WRAP);
      hEx.setGravity(Gravity.END);
      ui.gap(spreadCard, 5);
      ui.divider(spreadCard);
      ui.gap(spreadCard, 5);

      compareRow(
          ui,
          spreadCard,
          "Extreme Spread (hart-op-hart)",
          formatFixed(inc.extremeSpreadCenterMm, 2) + " mm",
          formatFixed(ex.extremeSpreadCenterMm, 2) + " mm");
      compareRow(
          ui,
          spreadCard,
          "Extreme Spread (incl. Ø)",
          formatFixed(inc.extremeSpreadEdgeMm, 2) + " mm",
          formatFixed(ex.extremeSpreadEdgeMm, 2) + " mm");
      compareRow(
          ui,
          spreadCard,
          "Gem. straal (Mean Radius)",
          formatFixed(inc.meanRadiusMm, 2) + " mm",
          formatFixed(ex.meanRadiusMm, 2) + " mm");
      compareRow(
          ui,
          spreadCard,
          "Zwaartepunt-afwijking",
          formatFixed(inc.centroidOffsetMm, 2) + " mm",
          formatFixed(ex.centroidOffsetMm, 2) + " mm");

      ui.gap(spreadCard, 8);
      LinearLayout impactBadge = ui.line(spreadCard, ui.col());
      ui.card(impactBadge, RED_BG, 10, 0);
      ui.pad(impactBadge, 10, 7, 7);
      ui.line(
          impactBadge,
          ui.label(
              "Effect van "
                  + report.outliers.size()
                  + (report.outliers.size() == 1 ? " uitschieter" : " uitschieters")
                  + ": ES hart-op-hart −"
                  + formatFixed(report.esCenterReductionPct, 0)
                  + "% · Mean Radius −"
                  + formatFixed(report.meanRadiusReductionPct, 0)
                  + "%",
              13,
              RED,
              true));
    } else {
      LinearLayout row1 = ui.line(spreadCard, ui.row());
      metricTile(
          ui,
          row1,
          "Extreme Spread (hart-op-hart)",
          formatFixed(inc.extremeSpreadCenterMm, 2) + " mm",
          TEAL);
      ui.gap(row1, 8);
      metricTile(
          ui,
          row1,
          "Extreme Spread (incl. Ø)",
          formatFixed(inc.extremeSpreadEdgeMm, 2) + " mm",
          INK);
      ui.gap(spreadCard, 8);
      LinearLayout row2 = ui.line(spreadCard, ui.row());
      metricTile(
          ui,
          row2,
          "Gem. straal (Mean Radius)",
          formatFixed(inc.meanRadiusMm, 2) + " mm",
          INK);
      ui.gap(row2, 8);
      metricTile(
          ui,
          row2,
          "Uitschieters",
          inc.pointCount < 4 ? "min. 4 punten" : "Geen (0)",
          inc.pointCount < 4 ? SUB : TEAL);
    }

    ui.gap(parent, 10);

    // 3. Centroid card relative to (0, 0)
    LinearLayout centroidCard = card(ui, parent);
    ui.line(centroidCard, ui.label("Zwaartepunt (Centroid t.o.v. 0,0)", 16, INK, true));
    ui.gap(centroidCard, 6);
    LinearLayout cRow = ui.line(centroidCard, ui.row());
    metricTile(ui, cRow, "Horizontaal (X)", inc.horizontalDirectionLabel(), INK);
    ui.gap(cRow, 8);
    metricTile(ui, cRow, "Verticaal (Y)", inc.verticalDirectionLabel(), INK);
    ui.gap(centroidCard, 6);
    ui.line(
        centroidCard,
        ui.label(
            "Totale afwijking tot nulpunt (0, 0): "
                + formatFixed(inc.centroidOffsetMm, 2)
                + " mm  (X = "
                + formatSigned(inc.centroidXMm, 2)
                + " mm, Y = "
                + formatSigned(inc.centroidYMm, 2)
                + " mm)",
            13,
            SUB,
            false));
    if (report.hasOutliers()) {
      ui.gap(centroidCard, 4);
      ui.line(
          centroidCard,
          ui.label(
              "Excl. uitschieters: "
                  + ex.centroidSummary()
                  + " (afstand "
                  + formatFixed(ex.centroidOffsetMm, 2)
                  + " mm, verschuiving "
                  + formatFixed(report.centroidShiftMm, 2)
                  + " mm)",
              13,
              TEAL,
              true));
    }

    // 4. Axis variance & directional split (X vs Y)
    if (inc.hasSpread()) {
      ui.gap(parent, 10);
      LinearLayout axisCard = card(ui, parent);
      ui.line(axisCard, ui.label("As-afwijking (horizontaal vs. verticaal)", 16, INK, true));
      ui.gap(axisCard, 8);

      ClusterStats activeAxis = report.hasOutliers() ? ex : inc;
      if (report.hasOutliers()) {
        ui.line(
            axisCard,
            ui.label("Inclusief alle " + inc.pointCount + " punten:", 12, SUB, true));
        ui.gap(axisCard, 4);
      }
      axisComparisonBlock(ui, axisCard, inc);

      if (report.hasOutliers() && ex.hasSpread()) {
        ui.gap(axisCard, 10);
        ui.divider(axisCard);
        ui.gap(axisCard, 8);
        ui.line(
            axisCard,
            ui.label("Exclusief uitschieters (" + ex.pointCount + " kernpunten):", 12, TEAL, true));
        ui.gap(axisCard, 4);
        axisComparisonBlock(ui, axisCard, activeAxis);
      }
    }

    // 5. Outlier list details
    if (report.hasOutliers()) {
      ui.gap(parent, 10);
      LinearLayout outCard = card(ui, parent);
      ui.line(
          outCard,
          ui.label(
              "Gedetecteerde uitschieters (" + report.outliers.size() + ")", 16, RED, true));
      ui.gap(outCard, 4);
      ui.line(
          outCard,
          ui.label(
              "Automatisch herkend via robuuste mediaan-afstand (kernmediaan "
                  + formatFixed(report.medianRadiusMm, 2)
                  + " mm, MAD "
                  + formatFixed(report.madRadiusMm, 2)
                  + " mm).",
              12,
              SUB,
              false));
      ui.gap(outCard, 8);
      for (OutlierInfo info : report.outliers) {
        String loc =
            (includeBullInOutlier ? "Vak " + (info.point.bullIndex + 1) + " · " : "Punt #" + (info.index + 1) + " · ")
                + "("
                + formatSigned(info.point.xDouble(), 2)
                + "; "
                + formatSigned(info.point.yDouble(), 2)
                + ") mm";
        String dist =
            "Afstand tot kern: "
                + formatFixed(info.distanceFromCoreMm, 2)
                + " mm (z = "
                + formatFixed(info.modifiedZScore, 1)
                + ")";
        LinearLayout row = ui.line(outCard, ui.col());
        ui.card(row, RED_BG, 10, 0);
        ui.pad(row, 10, 6, 6);
        ui.line(row, ui.label(loc, 13, RED, true));
        ui.line(row, ui.label(dist, 12, INK, false));
        ui.gap(outCard, 5);
      }
    }
  }

  private static void axisComparisonBlock(Ui ui, LinearLayout parent, ClusterStats st) {
    LinearLayout row = ui.line(parent, ui.row());
    metricTile(
        ui,
        row,
        "X-as (horizontaal)",
        "Var " + formatFixed(st.varianceXMm2, 2) + " mm²",
        "σx " + formatFixed(st.stdDevXMm, 2) + " mm · breedte " + formatFixed(st.spreadXMm, 2) + " mm",
        INK);
    ui.gap(row, 8);
    metricTile(
        ui,
        row,
        "Y-as (verticaal)",
        "Var " + formatFixed(st.varianceYMm2, 2) + " mm²",
        "σy " + formatFixed(st.stdDevYMm, 2) + " mm · hoogte " + formatFixed(st.spreadYMm, 2) + " mm",
        INK);

    // Visual proportional X vs Y bar
    double totalSd = st.stdDevXMm + st.stdDevYMm;
    if (totalSd > 1e-6) {
      ui.gap(parent, 8);
      float shareX = (float) (st.stdDevXMm / totalSd);
      float shareY = 1f - shareX;
      LinearLayout bar = ui.line(parent, ui.row());
      View leftBar = new View(ui.a);
      leftBar.setBackgroundColor(TEAL);
      View rightBar = new View(ui.a);
      rightBar.setBackgroundColor(WARN);
      bar.addView(leftBar, new LinearLayout.LayoutParams(0, ui.dp(8), Math.max(0.03f, shareX)));
      bar.addView(rightBar, new LinearLayout.LayoutParams(0, ui.dp(8), Math.max(0.03f, shareY)));
      ui.gap(parent, 4);
      LinearLayout labels = ui.line(parent, ui.row());
      ui.flex(
          labels,
          ui.label(
              "Horizontaal " + Math.round(shareX * 100) + "%", 11, TEAL, true));
      TextView rLabel =
          ui.add(
              labels,
              ui.label("Verticaal " + Math.round(shareY * 100) + "%", 11, WARN, true),
              WRAP,
              WRAP);
      rLabel.setGravity(Gravity.END);
    }
  }

  private static void renderFindings(Ui ui, LinearLayout parent, List<PatternFinding> findings) {
    for (PatternFinding f : findings) {
      LinearLayout box = ui.line(parent, ui.col());
      int bg = f.severity == Severity.ATTENTION ? WARN_BG : f.severity == Severity.OK ? OK_BG : FAINT;
      int fg = f.severity == Severity.ATTENTION ? WARN : f.severity == Severity.OK ? TEAL : INK;
      ui.card(box, bg, 12, 0);
      ui.pad(box, 12, 9, 9);
      ui.line(box, ui.label(f.title, 14, fg, true));
      ui.gap(box, 2);
      ui.line(box, ui.label(f.detail, 13, INK, false));
      ui.gap(parent, 6);
    }
  }

  private static void compareRow(
      Ui ui, LinearLayout parent, String label, String incVal, String exVal) {
    LinearLayout row = ui.line(parent, ui.row());
    ui.pad(row, 0, 3, 3);
    ui.flex(row, ui.label(label, 13, INK, false));
    TextView vInc = ui.add(row, ui.label(incVal, 13, SUB, true), 86, WRAP);
    vInc.setGravity(Gravity.END);
    TextView vEx = ui.add(row, ui.label(exVal, 13, TEAL, true), 86, WRAP);
    vEx.setGravity(Gravity.END);
  }

  private static LinearLayout card(Ui ui, LinearLayout parent) {
    LinearLayout box = ui.line(parent, ui.col());
    ui.card(box, WHITE, 16, LINE);
    ui.pad(box, 14, 12, 12);
    return box;
  }

  private static void metricTile(
      Ui ui, LinearLayout parent, String title, String value, int valueColor) {
    metricTile(ui, parent, title, value, null, valueColor);
  }

  private static void metricTile(
      Ui ui, LinearLayout parent, String title, String value, String sub, int valueColor) {
    LinearLayout tile = ui.flex(parent, ui.col());
    ui.card(tile, FAINT, 11, 0);
    ui.pad(tile, 9, 7, 7);
    ui.line(tile, ui.label(title, 11, SUB, false));
    ui.gap(tile, 2);
    ui.line(tile, ui.label(value, 15, valueColor, true));
    if (sub != null) {
      ui.gap(tile, 2);
      ui.line(tile, ui.label(sub, 11, SUB, false));
    }
  }

  private ClusterPanel() {}
}
