package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;
import static org.scorelog.manual.TargetGeometry.*;
import static org.scorelog.manual.Ui.*;

import android.app.AlertDialog;
import android.app.Dialog;
import android.os.Bundle;
import android.text.InputType;
import android.view.*;
import android.widget.*;
import java.math.BigDecimal;
import java.util.*;

/**
 * Full-screen interactive 2D coordinate entry and live scoring dialog for BR50 (25 sub-diagrams)
 * and ISSF (single large diagram). Supports tap/drag placement, exact decimal (x, y) input,
 * inward/outward edge detection toggle, point diameter selection, and undo.
 */
final class DiagramSheet extends Dialog {
  private final MainActivity a;
  private final Turn target;
  private final Ui ui;
  private final boolean isBr50;

  private GeometryData current;
  private final Deque<GeometryData> undoStack = new ArrayDeque<>();
  private int activeBull = 0;
  private boolean showBrOverview = false;
  private boolean showOverlay = true;
  private String selectedId;
  private boolean submitted;

  private TextView profileChip, edgeChip, diameterChip;
  private TextView scoreHeadline, scoreSub, bullHeaderLabel;
  private TextView zoomLabel, panToggle, overlayToggle, undoBtn, overviewToggle;
  private LinearLayout brNavBar, brOverviewContainer, detailContainer, pointListContainer;
  private TargetDiagramView canvasView;

  private static final String[][] DIAMETER_PRESETS = {
    {".224\" BR50 (5,6896 mm)", "5.6896"},
    {".22 LR (5,60 mm)", "5.60"},
    {"4,5 mm lucht (.177)", "4.50"},
    {"9×19 mm (9,01 mm)", "9.01"},
    {".38 / .357 (9,07 mm)", "9.07"},
    {".45 ACP (11,43 mm)", "11.43"},
  };

  DiagramSheet(MainActivity a, Turn target) {
    super(a, R.style.App);
    this.a = a;
    this.target = target;
    this.ui = a.ui;
    this.isBr50 = target.variant == Variant.BR50;
    this.current =
        target.scores.geometry != null
            ? target.scores.geometry.copy()
            : GeometryData.empty(target.variant);
    setOwnerActivity(a);
  }

  @Override
  protected void onCreate(Bundle state) {
    super.onCreate(state);
    LinearLayout root = ui.col();
    root.setBackgroundColor(BG);
    root.setGravity(Gravity.TOP);
    root.setOnApplyWindowInsetsListener(
        (v, i) -> {
          v.setPadding(
              i.getSystemWindowInsetLeft(),
              i.getSystemWindowInsetTop(),
              i.getSystemWindowInsetRight(),
              i.getSystemWindowInsetBottom());
          return i;
        });
    setContentView(root);
    getWindow().setLayout(FILL, FILL);

    // Header
    LinearLayout header =
        ui.bar(root, isBr50 ? "2D-diagram · BR50" : "2D-diagram · ISSF", this::cancel);
    TextView switchManual =
        ui.add(
            header,
            ui.btn(
                "Cijfers",
                PEN,
                0,
                TEAL,
                () -> {
                  dismiss();
                  a.scores(target);
                }),
            WRAP,
            48);
    switchManual.setTextSize(14);

    LinearLayout scroll = ui.scroll(root);
    ui.pad(scroll, ui.compact() ? 10 : 14, 4, 14);

    // Geometry config strip: Profile, Edge Mode, Point Diameter
    LinearLayout configRow = ui.line(scroll, ui.row());
    profileChip = chip(configRow, "", this::chooseProfile);
    ui.gap(configRow, 6);
    edgeChip = chip(configRow, "", this::toggleEdgeMode);
    ui.gap(configRow, 6);
    diameterChip = chip(configRow, "", this::chooseDiameter);
    ui.gap(scroll, 8);

    // Live score summary banner
    LinearLayout scoreBanner = ui.line(scroll, ui.col());
    ui.card(scoreBanner, PALE, 14, 0);
    ui.pad(scoreBanner, 12, 8, 8);
    scoreHeadline = ui.line(scoreBanner, ui.label("", 18, TEAL, true));
    scoreSub = ui.line(scoreBanner, ui.label("", 13, INK, false));
    ui.gap(scroll, 8);

    // BR50 sub-diagram navigation bar
    if (isBr50) {
      brNavBar = ui.line(scroll, ui.row());
      ui.card(brNavBar, WHITE, 12, LINE);
      ui.pad(brNavBar, 6, 4, 4);
      TextView prevBtn =
          ui.add(
              brNavBar,
              ui.btn("◀", null, FAINT, INK, () -> selectBull((activeBull + BR50_BULLS - 1) % BR50_BULLS)),
              44,
              42);
      prevBtn.setMinimumWidth(ui.dp(42));
      bullHeaderLabel = ui.flex(brNavBar, ui.centered("", 15, INK, true));
      TextView nextBtn =
          ui.add(
              brNavBar,
              ui.btn("▶", null, FAINT, INK, () -> selectBull((activeBull + 1) % BR50_BULLS)),
              44,
              42);
      nextBtn.setMinimumWidth(ui.dp(42));
      ui.gap(brNavBar, 6);
      overviewToggle =
          ui.add(
              brNavBar,
              ui.btn(
                  "5×5 vel",
                  null,
                  PALE,
                  TEAL,
                  () -> {
                    showBrOverview = !showBrOverview;
                    refresh();
                  }),
              WRAP,
              42);
      overviewToggle.setTextSize(13);
      ui.gap(scroll, 8);

      brOverviewContainer = ui.line(scroll, ui.col());
      brOverviewContainer.setVisibility(View.GONE);
    }

    // Detail canvas container
    detailContainer = ui.line(scroll, ui.col());

    canvasView = new TargetDiagramView(a);
    canvasView.setListener(
        new TargetDiagramView.Listener() {
          @Override
          public void onAddPoint(BigDecimal xMm, BigDecimal yMm) {
            addPoint(xMm, yMm, false);
          }

          @Override
          public void onMovePoint(String pointId, BigDecimal xMm, BigDecimal yMm) {
            movePoint(pointId, xMm, yMm);
          }

          @Override
          public void onSelectPoint(String pointId) {
            selectedId = pointId;
            refreshPointListOnly();
          }
        });
    LinearLayout canvasFrame = ui.line(detailContainer, ui.col());
    ui.card(canvasFrame, WHITE, 14, LINE);
    ui.pad(canvasFrame, 3, 3, 3);
    ui.line(canvasFrame, canvasView);
    ui.gap(detailContainer, 8);

    // Zoom & mode toolbar
    LinearLayout zoomBar = ui.line(detailContainer, ui.row());
    ui.add(
        zoomBar,
        ui.btn(
            "−",
            null,
            WHITE,
            INK,
            () -> {
              canvasView.setZoom(canvasView.getZoom() / 1.4f);
              updateZoomControls();
            }),
        44,
        42);
    ui.gap(zoomBar, 4);
    zoomLabel =
        ui.add(
            zoomBar,
            ui.btn(
                "1,0×",
                null,
                WHITE,
                TEAL,
                () -> {
                  canvasView.resetView();
                  updateZoomControls();
                }),
            56,
            42);
    zoomLabel.setTextSize(13);
    ui.gap(zoomBar, 4);
    ui.add(
        zoomBar,
        ui.btn(
            "+",
            null,
            WHITE,
            INK,
            () -> {
              canvasView.setZoom(canvasView.getZoom() * 1.4f);
              updateZoomControls();
            }),
        44,
        42);
    ui.gap(zoomBar, 6);
    panToggle =
        ui.flex(
            zoomBar,
            ui.btn(
                "Plaatsen",
                null,
                PALE,
                TEAL,
                () -> {
                  canvasView.setPanMode(!canvasView.isPanMode());
                  updateZoomControls();
                }));
    panToggle.setTextSize(13);
    ui.gap(zoomBar, 6);
    overlayToggle =
        ui.flex(
            zoomBar,
            ui.btn(
                "Cluster aan",
                null,
                PALE,
                TEAL,
                () -> {
                  showOverlay = !showOverlay;
                  canvasView.setShowClusterOverlay(showOverlay);
                  updateZoomControls();
                }));
    overlayToggle.setTextSize(13);
    ui.gap(detailContainer, 8);

    // Quick coordinate entry actions
    LinearLayout toolRow = ui.line(detailContainer, ui.row());
    TextView exactBtn =
        ui.flex(toolRow, ui.btn("+ Coördinaat (x, y)", PLUS, WHITE, TEAL, () -> showCoordinateDialog(null)));
    ui.ripple(exactBtn, WHITE, 12, LINE);
    exactBtn.setTextSize(14);
    ui.gap(toolRow, 6);
    TextView missBtn =
        ui.add(toolRow, ui.btn("+ Misser", null, CREAM, WARN, () -> addPoint(BigDecimal.ZERO, BigDecimal.ZERO, true)), WRAP, 48);
    missBtn.setTextSize(13);
    ui.gap(toolRow, 6);
    undoBtn = ui.add(toolRow, ui.btn("Herstel", UNDO, FAINT, INK, this::undo), WRAP, 48);
    undoBtn.setTextSize(13);
    ui.gap(detailContainer, 10);

    ui.line(
        detailContainer,
        ui.label(
            "Tik op het diagram om een punt te plaatsen, sleep een geselecteerd punt om te"
                + " verfijnen, of gebruik '+ Coördinaat (x, y)' voor exacte mm-waarden.",
            12,
            SUB,
            false));
    ui.gap(detailContainer, 10);

    pointListContainer = ui.line(detailContainer, ui.col());

    // Bottom save bar
    LinearLayout actions = ui.line(root, ui.row());
    ui.pad(actions, 14, 8, 10);
    ui.add(actions, ui.link("Annuleren", this::cancel), WRAP, 52);
    ui.gap(actions, 8);
    ui.flex(actions, ui.primary("Opslaan & analyseren", this::apply));

    refresh();
  }

  private TextView chip(LinearLayout parent, String text, Runnable action) {
    TextView t = ui.flex(parent, ui.btn(text, null, WHITE, INK, action));
    ui.ripple(t, WHITE, 12, LINE);
    t.setTextSize(13);
    t.setMinHeight(ui.dp(42));
    ui.pad(t, 6, 4, 4);
    return t;
  }

  private void selectBull(int index) {
    activeBull = index;
    showBrOverview = false;
    selectedId = null;
    refresh();
  }

  private void pushUndo() {
    undoStack.push(current.copy());
    if (undoStack.size() > 40) undoStack.removeLast();
  }

  private void undo() {
    if (undoStack.isEmpty()) return;
    current = undoStack.pop();
    selectedId = null;
    refresh();
  }

  private void addPoint(BigDecimal xMm, BigDecimal yMm, boolean miss) {
    pushUndo();
    List<DataPoint> next = new ArrayList<>(current.points);
    DataPoint added = DataPoint.create(isBr50 ? activeBull : 0, xMm, yMm, miss);
    next.add(added);
    current = current.withPoints(next);
    selectedId = added.id;
    refresh();
  }

  private void movePoint(String pointId, BigDecimal xMm, BigDecimal yMm) {
    pushUndo();
    List<DataPoint> next = new ArrayList<>(current.points.size());
    for (DataPoint p : current.points) {
      if (p.id.equals(pointId)) {
        next.add(new DataPoint(p.id, p.bullIndex, xMm, yMm, p.miss));
      } else {
        next.add(p);
      }
    }
    current = current.withPoints(next);
    selectedId = pointId;
    refresh();
  }

  private void deletePoint(String pointId) {
    pushUndo();
    List<DataPoint> next = new ArrayList<>(current.points.size());
    for (DataPoint p : current.points) {
      if (!p.id.equals(pointId)) next.add(p);
    }
    current = current.withPoints(next);
    if (pointId.equals(selectedId)) selectedId = null;
    refresh();
  }

  private void chooseProfile() {
    if (isBr50) {
      Toast.makeText(a, "WRABF BR50 · 25 vakken van 50×50 mm (ringen 5–10 + 4-pt zone)", Toast.LENGTH_SHORT).show();
      return;
    }
    String[] labels = {Profile.ISSF_PRECISION.title, Profile.ISSF_RAPID.title};
    Profile[] options = {Profile.ISSF_PRECISION, Profile.ISSF_RAPID};
    new AlertDialog.Builder(a)
        .setTitle("ISSF-diagramprofiel")
        .setItems(
            labels,
            (d, which) -> {
              Profile chosen = options[which];
              if (chosen == current.profile) return;
              pushUndo();
              // Keep existing coordinates clamped to the new profile's card bounds.
              List<DataPoint> kept = new ArrayList<>(current.points);
              current = new GeometryData(chosen, current.edgeMode, current.pointDiameterMm, kept);
              refresh();
            })
        .show();
  }

  private void toggleEdgeMode() {
    String[] labels = {
      EdgeMode.INWARD.label + "\n" + EdgeMode.INWARD.description,
      EdgeMode.OUTWARD.label + "\n" + EdgeMode.OUTWARD.description,
    };
    EdgeMode[] modes = {EdgeMode.INWARD, EdgeMode.OUTWARD};
    new AlertDialog.Builder(a)
        .setTitle("Randdetectie op cirkelranden")
        .setItems(
            labels,
            (d, which) -> {
              if (modes[which] == current.edgeMode) return;
              pushUndo();
              current = current.withEdgeMode(modes[which]);
              refresh();
            })
        .show();
  }

  private void chooseDiameter() {
    String[] items = new String[DIAMETER_PRESETS.length + 1];
    for (int i = 0; i < DIAMETER_PRESETS.length; i++) items[i] = DIAMETER_PRESETS[i][0];
    items[DIAMETER_PRESETS.length] = "Eigen puntdiameter invullen…";
    new AlertDialog.Builder(a)
        .setTitle("Puntdiameter (mm)")
        .setItems(
            items,
            (d, which) -> {
              if (which < DIAMETER_PRESETS.length) {
                pushUndo();
                current = current.withPointDiameter(new BigDecimal(DIAMETER_PRESETS[which][1]));
                refresh();
              } else {
                askCustomDiameter();
              }
            })
        .show();
  }

  private void askCustomDiameter() {
    EditText input = new EditText(a);
    input.setInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL);
    input.setText(formatExact(current.pointDiameterMm));
    input.setHint("bv. 5,60");
    LinearLayout box = ui.col();
    ui.pad(box, 20, 10, 4);
    ui.line(box, ui.label("Vaste puntdiameter in mm (0 – 50 mm):", 14, SUB, false));
    ui.gap(box, 8);
    ui.line(box, input);
    new AlertDialog.Builder(a)
        .setTitle("Eigen puntdiameter")
        .setView(box)
        .setNegativeButton("Annuleren", null)
        .setPositiveButton(
            "Toepassen",
            (d, w) -> {
              try {
                BigDecimal val = parseDiameterMm(input.getText().toString());
                pushUndo();
                current = current.withPointDiameter(val);
                refresh();
              } catch (IllegalArgumentException ex) {
                Toast.makeText(a, ex.getMessage(), Toast.LENGTH_LONG).show();
              }
            })
        .show();
  }

  private void showCoordinateDialog(DataPoint editing) {
    LinearLayout box = ui.col();
    ui.pad(box, 20, 10, 4);
    BigDecimal halfW = current.profile.halfWidthMm;
    BigDecimal halfH = current.profile.halfHeightMm;
    ui.line(
        box,
        ui.label(
            "Exacte coördinaten in mm t.o.v. (0, 0). +X = rechts, +Y = boven. Bereik: ±"
                + formatExact(halfW)
                + " mm.",
            13,
            SUB,
            false));
    ui.gap(box, 10);

    LinearLayout row = ui.line(box, ui.row());
    LinearLayout colX = ui.flex(row, ui.col());
    ui.line(colX, ui.label("X (mm)", 14, INK, true));
    EditText editX = new EditText(a);
    editX.setInputType(
        InputType.TYPE_CLASS_NUMBER
            | InputType.TYPE_NUMBER_FLAG_DECIMAL
            | InputType.TYPE_NUMBER_FLAG_SIGNED);
    editX.setHint("bv. 3,175");
    if (editing != null) editX.setText(formatExact(editing.xMm));
    ui.line(colX, editX);

    ui.gap(row, 12);

    LinearLayout colY = ui.flex(row, ui.col());
    ui.line(colY, ui.label("Y (mm)", 14, INK, true));
    EditText editY = new EditText(a);
    editY.setInputType(
        InputType.TYPE_CLASS_NUMBER
            | InputType.TYPE_NUMBER_FLAG_DECIMAL
            | InputType.TYPE_NUMBER_FLAG_SIGNED);
    editY.setHint("bv. -1,50");
    if (editing != null) editY.setText(formatExact(editing.yMm));
    ui.line(colY, editY);

    AlertDialog.Builder b =
        new AlertDialog.Builder(a)
            .setTitle(
                editing == null
                    ? (isBr50 ? "Punt in vak " + (activeBull + 1) : "Exact punt toevoegen")
                    : "Coördinaten aanpassen")
            .setView(box)
            .setNegativeButton("Annuleren", null)
            .setPositiveButton(
                editing == null ? "Toevoegen" : "Opslaan",
                (d, w) -> {
                  try {
                    BigDecimal x = parseSignedMm(editX.getText().toString());
                    BigDecimal y = parseSignedMm(editY.getText().toString());
                    if (x.abs().compareTo(halfW) > 0 || y.abs().compareTo(halfH) > 0) {
                      Toast.makeText(
                              a,
                              "Coördinaten moeten binnen ±" + formatExact(halfW) + " mm liggen.",
                              Toast.LENGTH_LONG)
                          .show();
                      return;
                    }
                    if (editing == null) addPoint(x, y, false);
                    else movePoint(editing.id, x, y);
                  } catch (IllegalArgumentException ex) {
                    Toast.makeText(a, ex.getMessage(), Toast.LENGTH_LONG).show();
                  }
                });
    if (editing != null) {
      b.setNeutralButton("Verwijderen", (d, w) -> deletePoint(editing.id));
    }
    b.show();
  }

  private void updateZoomControls() {
    zoomLabel.setText(formatFixed(canvasView.getZoom(), 1) + "×");
    panToggle.setText(canvasView.isPanMode() ? "Verschuiven" : "Plaatsen");
    ui.ripple(
        panToggle,
        canvasView.isPanMode() ? CREAM : PALE,
        12,
        0);
    panToggle.setTextColor(canvasView.isPanMode() ? WARN : TEAL);
    overlayToggle.setText(showOverlay ? "Cluster aan" : "Cluster uit");
    ui.ripple(overlayToggle, showOverlay ? PALE : FAINT, 12, 0);
    overlayToggle.setTextColor(showOverlay ? TEAL : SUB);
  }

  private void refresh() {
    ClusterAnalyzer.SheetAnalysis analysis = ClusterAnalyzer.analyzeSheet(current);
    SheetScore score = analysis.score;

    profileChip.setText(current.profile.shortName);
    edgeChip.setText(current.edgeMode.label);
    diameterChip.setText("Ø " + formatExact(current.pointDiameterMm) + " mm");

    if (isBr50) {
      scoreHeadline.setText(
          "Totaal "
              + score.total
              + " / "
              + score.maximum
              + (score.innerTenCount > 0 ? " (" + score.innerTenCount + "X)" : ""));
      scoreSub.setText(
          score.filledBulls
              + "/25 vakken ingevuld · "
              + score.totalPoints
              + " punten · laagste per vak telt"
              + (score.edgeAffectedCount > 0
                  ? " · " + score.edgeAffectedCount + " randcontact"
                  : ""));
      BullScore bs = score.bullScores.get(activeBull);
      String bullScoreTxt =
          !bs.isFilled()
              ? "open"
              : (bs.countedInnerTen ? bs.countedScore + "X" : String.valueOf(bs.countedScore))
                  + " ("
                  + bs.pointScores.size()
                  + (bs.pointScores.size() == 1 ? " pt)" : " ptn)");
      bullHeaderLabel.setText("Vak " + (activeBull + 1) + " · " + bullScoreTxt);
      overviewToggle.setText(showBrOverview ? "Detail vak" : "5×5 vel");
    } else {
      scoreHeadline.setText(
          score.totalPoints == 0
              ? "Nog geen punten geplaatst"
              : "Score "
                  + score.total
                  + " / "
                  + score.maximum
                  + (score.innerTenCount > 0 ? " (" + score.innerTenCount + "X)" : ""));
      String sub =
          score.totalPoints == 0
              ? current.edgeMode.description
              : score.totalPoints
                  + (score.totalPoints == 1 ? " punt" : " punten")
                  + (score.missCount > 0 ? " · " + score.missCount + " misser" : "")
                  + (score.edgeAffectedCount > 0
                      ? " · " + score.edgeAffectedCount + " randcontact"
                      : "")
                  + (analysis.overall.inclusive.hasSpread()
                      ? " · ES "
                          + formatFixed(analysis.overall.inclusive.extremeSpreadCenterMm, 1)
                          + " mm"
                      : "");
      scoreSub.setText(sub);
    }

    undoBtn.setAlpha(undoStack.isEmpty() ? 0.45f : 1.0f);
    undoBtn.setEnabled(!undoStack.isEmpty());

    if (isBr50) {
      brOverviewContainer.setVisibility(showBrOverview ? View.VISIBLE : View.GONE);
      detailContainer.setVisibility(showBrOverview ? View.GONE : View.VISIBLE);
      if (showBrOverview) renderBr50Overview(analysis);
    }

    BullScore activeBullScore = score.bullScores.get(isBr50 ? activeBull : 0);
    ClusterAnalyzer.ClusterReport activeCluster =
        isBr50 ? analysis.perBull.get(activeBull).cluster : analysis.overall;
    canvasView.setData(
        current.profile,
        current.edgeMode,
        current.pointDiameterMm,
        isBr50 ? activeBull : 0,
        activeBullScore.pointScores,
        activeCluster,
        selectedId);
    updateZoomControls();
    renderPointList(activeBullScore, activeCluster);
  }

  private void refreshPointListOnly() {
    ClusterAnalyzer.SheetAnalysis analysis = ClusterAnalyzer.analyzeSheet(current);
    BullScore activeBullScore = analysis.score.bullScores.get(isBr50 ? activeBull : 0);
    ClusterAnalyzer.ClusterReport activeCluster =
        isBr50 ? analysis.perBull.get(activeBull).cluster : analysis.overall;
    renderPointList(activeBullScore, activeCluster);
  }

  private void renderBr50Overview(ClusterAnalyzer.SheetAnalysis analysis) {
    brOverviewContainer.removeAllViews();
    ui.line(
        brOverviewContainer,
        ui.label("Tik op een sub-diagram (1–25) om punten te plaatsen of aan te passen.", 13, SUB, false));
    ui.gap(brOverviewContainer, 8);
    for (int row = 0; row < 5; row++) {
      LinearLayout line = ui.line(brOverviewContainer, ui.row());
      for (int col = 0; col < 5; col++) {
        int idx = row * 5 + col;
        if (col > 0) ui.gap(line, 5);
        BullScore bs = analysis.score.bullScores.get(idx);
        ClusterAnalyzer.BullClusterSummary summary = analysis.perBull.get(idx);
        LinearLayout cell = ui.flex(line, ui.col());
        boolean isCurrent = idx == activeBull;
        int bg =
            !bs.isFilled()
                ? BoxTable.OPEN
                : bs.countedScore == 0 ? CREAM : BoxTable.TINT;
        int border = isCurrent ? TEAL : LINE;
        ui.ripple(cell, bg, 10, border);
        ui.pad(cell, 4, 6, 6);
        cell.setMinimumHeight(ui.dp(62));
        cell.setOnClickListener(v -> selectBull(idx));

        ui.line(cell, ui.centered(String.valueOf(idx + 1), 11, SUB, true));
        String scoreTxt =
            !bs.isFilled()
                ? "–"
                : bs.countedInnerTen ? bs.countedScore + "X" : String.valueOf(bs.countedScore);
        int inkColor = !bs.isFilled() ? SUB : bs.countedScore == 0 ? WARN : TEAL;
        ui.line(cell, ui.centered(scoreTxt, 16, inkColor, true));

        String meta =
            !bs.isFilled()
                ? "open"
                : summary.hasSpread()
                    ? "ES " + formatFixed(summary.cluster.inclusive.extremeSpreadCenterMm, 1)
                    : bs.pointScores.size() + " pt";
        ui.line(cell, ui.centered(meta, 10, SUB, false));
      }
      ui.gap(brOverviewContainer, 5);
    }
    ui.gap(brOverviewContainer, 6);
    if (analysis.overall.inclusive.hasSpread()) {
      LinearLayout mini = ui.line(brOverviewContainer, ui.col());
      ui.card(mini, WHITE, 12, LINE);
      ui.pad(mini, 12, 8, 8);
      ui.line(
          mini,
          ui.label(
              "Vel-overzicht · ES hart-op-hart "
                  + formatFixed(analysis.overall.inclusive.extremeSpreadCenterMm, 2)
                  + " mm · Gem. straal "
                  + formatFixed(analysis.overall.inclusive.meanRadiusMm, 2)
                  + " mm",
              13,
              INK,
              true));
      ui.line(
          mini,
          ui.label(
              "Zwaartepunt t.o.v. (0, 0): " + analysis.overall.inclusive.centroidSummary(),
              12,
              SUB,
              false));
    }
  }

  private void renderPointList(BullScore bullScore, ClusterAnalyzer.ClusterReport cluster) {
    pointListContainer.removeAllViews();
    List<PointScore> list = bullScore.pointScores;
    if (list.isEmpty()) {
      ui.line(
          pointListContainer,
          ui.centered(
              isBr50
                  ? "Nog geen punten in vak " + (activeBull + 1)
                  : "Nog geen datapunten geplaatst",
              14,
              SUB,
              false));
      return;
    }

    String headingText =
        isBr50
            ? "Punten in vak " + (activeBull + 1) + " (" + list.size() + ")"
            : "Geplaatste punten (" + list.size() + ")";
    ui.line(pointListContainer, ui.tag(headingText.toUpperCase(NL), SUB));
    ui.gap(pointListContainer, 6);

    for (int i = 0; i < list.size(); i++) {
      PointScore ps = list.get(i);
      boolean isSelected = ps.point.id.equals(selectedId);
      boolean isOutlier = cluster.outlierIds.contains(ps.point.id);

      LinearLayout row = ui.line(pointListContainer, ui.row());
      ui.ripple(row, isSelected ? PALE : WHITE, 12, isSelected ? TEAL : LINE);
      ui.pad(row, 10, 8, 8);
      row.setOnClickListener(
          v -> {
            selectedId = ps.point.id;
            canvasView.setData(
                current.profile,
                current.edgeMode,
                current.pointDiameterMm,
                isBr50 ? activeBull : 0,
                list,
                cluster,
                selectedId);
            if (!ps.point.miss) showCoordinateDialog(ps.point);
            else confirmDeleteMiss(ps.point);
          });

      // Score badge
      TextView badge =
          ui.add(
              row,
              ui.centered(
                  ps.point.miss ? "0" : ps.shortScore(),
                  15,
                  ps.duplicateIgnored ? SUB : ps.rawScore == 0 ? WARN : TEAL,
                  true),
              44,
              36);
      ui.card(badge, ps.duplicateIgnored ? FAINT : ps.rawScore == 0 ? CREAM : PALE, 9, 0);
      ui.gap(row, 10);

      LinearLayout info = ui.flex(row, ui.col());
      String coordLine =
          ps.point.miss
              ? "Expliciete misser"
              : "#"
                  + (i + 1)
                  + "  ("
                  + formatSigned(ps.point.xDouble(), 2)
                  + "; "
                  + formatSigned(ps.point.yDouble(), 2)
                  + ") mm";
      ui.line(info, ui.label(coordLine, 14, INK, true));

      List<String> tags = new ArrayList<>();
      if (!ps.point.miss) {
        tags.add("d=" + formatFixed(ps.distanceMm, 2) + " mm");
        if (ps.exactTangent) tags.add("exact raakpunt");
        else if (ps.edgeAffected)
          tags.add(
              current.edgeMode == EdgeMode.INWARD
                  ? "randcontact (+1 ring)"
                  : "overschrijdt rand (−1 ring)");
        if (!Double.isNaN(ps.nearestEdgeDeltaMm) && Math.abs(ps.nearestEdgeDeltaMm) <= 1.0) {
          String ringName = ps.nearestIsInnerTen ? "X" : "ring " + ps.nearestRingValue;
          tags.add("marge " + ringName + ": " + formatSigned(ps.nearestEdgeDeltaMm, 2) + " mm");
        }
      }
      if (ps.duplicateIgnored) tags.add("duplicaat (laagste telt)");
      if (isOutlier) tags.add("uitschieter");

      if (!tags.isEmpty()) {
        int metaColor = isOutlier ? RED : ps.edgeAffected ? WARN : SUB;
        ui.line(info, ui.label(String.join(" · ", tags), 12, metaColor, isOutlier));
      }

      ImageButton del = ui.add(row, ui.icon(BIN, "Verwijderen", RED, () -> deletePoint(ps.point.id)), 40, 40);
      del.setMinimumWidth(ui.dp(36));
      ui.gap(pointListContainer, 5);
    }
  }

  private void confirmDeleteMiss(DataPoint miss) {
    new AlertDialog.Builder(a)
        .setTitle("Misser verwijderen?")
        .setNegativeButton("Annuleren", null)
        .setPositiveButton("Verwijderen", (d, w) -> deletePoint(miss.id))
        .show();
  }

  private void apply() {
    if (submitted || !isShowing()) return;
    Scores next = target.scores.copy();
    TargetGeometry.syncToScores(next, current);
    submitted = true;
    if (a.applyScores(target, next)) dismiss();
    else submitted = false;
  }
}
