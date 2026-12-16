package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;
import static org.scorelog.manual.Ui.*;

import android.app.*;
import android.content.res.Configuration;
import android.os.Bundle;
import android.view.*;
import android.widget.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Consumer;

public final class MainActivity extends Activity {
  private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("d MMMM uuuu", NL);
  private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm", NL);
  private final ExecutorService worker = Executors.newSingleThreadExecutor();
  private Archive files;
  private FrameLayout root;
  Ui ui;
  String anchorId;
  int period;
  private ScoreSheet form;
  private DiagramSheet diagramForm;
  private boolean busy;
  private final ArrayDeque<Route> stack = new ArrayDeque<>();
  private Archive.Records records;

  private enum Screen {
    START,
    HISTORY,
    DETAILS,
    CHART
  }

  private static final class Route {
    final Screen name;
    String id;
    int period;

    Route(Screen name, String id) {
      this.name = name;
      this.id = id;
    }
  }

  @Override
  protected void onCreate(Bundle state) {
    super.onCreate(state);
    ui = new Ui(this);
    files = new Archive(this);
    root = new FrameLayout(this);
    root.setBackgroundColor(BG);
    getWindow()
        .getDecorView()
        .setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
                | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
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
    stack.push(new Route(Screen.START, null));
    if (state != null) {
      ArrayList<String> saved = state.getStringArrayList("routes");
      if (saved != null)
        for (String key : saved) {
          String[] fields = key.split("/", -1);
          Route r = new Route(Screen.valueOf(fields[0]), fields[1].isEmpty() ? null : fields[1]);
          r.period = Integer.parseInt(fields[2]);
          stack.push(r);
        }
    }
    load();
  }

  private void remember() {
    if (stack.peek().name == Screen.CHART) {
      stack.peek().period = period;
      stack.peek().id = anchorId;
    }
  }

  @Override
  protected void onSaveInstanceState(Bundle state) {
    super.onSaveInstanceState(state);
    remember();
    ArrayList<String> names = new ArrayList<>();
    for (Iterator<Route> it = stack.descendingIterator(); it.hasNext(); ) {
      Route route = it.next();
      if (route.name != Screen.START)
        names.add(
            route.name.name() + "/" + (route.id == null ? "" : route.id) + "/" + route.period);
    }
    state.putStringArrayList("routes", names);
  }

  @Override
  public void onConfigurationChanged(Configuration c) {
    super.onConfigurationChanged(c);
    if (!busy && records != null) draw();
  }

  @Override
  protected void onDestroy() {
    if (form != null && form.isShowing()) form.dismiss();
    if (diagramForm != null && diagramForm.isShowing()) diagramForm.dismiss();
    worker.execute(files::close);
    worker.shutdown();
    super.onDestroy();
  }

  static String number(int n, String one, String many) {
    return n + " " + (n == 1 ? one : many);
  }

  private String stamp(Turn t) {
    return DAY.format(LocalDate.parse(t.day))
        + " · "
        + TIME.format(Instant.ofEpochMilli(t.firstSaved).atZone(ZoneId.systemDefault()));
  }

  LinearLayout page() {
    root.removeAllViews();
    LinearLayout p = ui.col();
    root.addView(p, new FrameLayout.LayoutParams(FILL, FILL));
    return p;
  }

  void homeLink(LinearLayout p) {
    TextView b = ui.line(p, ui.btn("Naar hoofdscherm", HOME, 0, TEAL, this::home));
    b.setMinimumHeight(ui.dp(52));
  }

  private void load() {
    busy = true;
    ui.flex(page(), ui.centered("Logboek openen…", 16, SUB, false));
    worker.execute(
        () -> {
          try {
            Archive.Records found = files.read();
            runOnUiThread(
                () -> {
                  if (isDestroyed()) return;
                  records = found;
                  busy = false;
                  draw();
                });
          } catch (RuntimeException failure) {
            runOnUiThread(
                () -> {
                  if (isDestroyed()) return;
                  busy = false;
                  LinearLayout body = ui.scroll(page());
                  ui.line(body, ui.label("Logboek kon niet worden geopend.", 18, INK, true));
                  ui.line(body, ui.link("Opnieuw proberen", this::load));
                });
          }
        });
  }

  private <T> void write(Callable<T> operation, Consumer<T> done, Runnable retry) {
    busy = true;
    ui.flex(page(), ui.centered("Even geduld…", 16, SUB, false));
    worker.execute(
        () -> {
          try {
            T result = operation.call();
            runOnUiThread(
                () -> {
                  if (isDestroyed()) return;
                  busy = false;
                  done.accept(result);
                  draw();
                });
          } catch (Exception error) {
            runOnUiThread(
                () -> {
                  if (isDestroyed()) return;
                  busy = false;
                  draw();
                  retry.run();
                  Toast.makeText(
                          this,
                          "Wijziging niet bewaard. Controleer de opslag en probeer opnieuw.",
                          Toast.LENGTH_LONG)
                      .show();
                });
          }
        });
  }

  void scores(Turn t) {
    if (busy || (form != null && form.isShowing()) || (diagramForm != null && diagramForm.isShowing()))
      return;
    form = new ScoreSheet(this, t);
    form.show();
  }

  void diagram(Turn t) {
    if (busy || (form != null && form.isShowing()) || (diagramForm != null && diagramForm.isShowing()))
      return;
    diagramForm = new DiagramSheet(this, t);
    diagramForm.show();
  }

  boolean applyScores(Turn t, Scores next) {
    if (busy) return false;
    // A retry can show edited values after an interrupted write. Only the stored row proves
    // equality.
    if (t.saved > 0) {
      for (Turn stored : records.items)
        if (stored.id.equals(t.id)
            && stored.saved == t.saved
            && BoxReport.same(stored.scores, next)) return true;
    }
    boolean openedAsDiagram = next.geometry != null && next.geometry.hasPoints();
    write(
        () -> files.save(t, next),
        updated -> {
          records.items.removeIf(item -> item.id.equals(t.id));
          records.items.add(0, updated);
          if (t.saved == 0) stack.push(new Route(Screen.DETAILS, t.id));
          Toast.makeText(this, "Sessie opgeslagen", Toast.LENGTH_SHORT).show();
        },
        () -> {
          Turn retryTurn = new Turn(t.id, t.day, t.variant, t.firstSaved, t.saved, next);
          if (openedAsDiagram) diagram(retryTurn);
          else scores(retryTurn);
        });
    return true;
  }

  private void confirm(Turn t) {
    new AlertDialog.Builder(this)
        .setTitle("Sessie verwijderen?")
        .setMessage(t.variant.title() + " · " + stamp(t) + "\nDeze sessie verdwijnt definitief.")
        .setNegativeButton("Annuleren", null)
        .setPositiveButton(
            "Verwijderen",
            (dialog, which) -> {
              if (busy) return;
              write(
                  () -> {
                    files.remove(t);
                    return t;
                  },
                  removed -> {
                    records.items.removeIf(item -> item.id.equals(removed.id));
                    stack.clear();
                    stack.push(new Route(Screen.START, null));
                    stack.push(new Route(Screen.HISTORY, null));
                  },
                  () -> {});
            })
        .show();
  }

  void home() {
    if (busy) return;
    stack.clear();
    stack.push(new Route(Screen.START, null));
    draw();
  }

  private void go(Screen name, String id) {
    if (busy) return;
    remember();
    stack.push(new Route(name, id));
    draw();
  }

  void openRecord(String id) {
    go(Screen.DETAILS, id);
  }

  void back() {
    if (busy) return;
    if (stack.size() < 2 || records == null) {
      finish();
      return;
    }
    stack.pop();
    draw();
  }

  @Override
  public void onBackPressed() {
    back();
  }

  private void draw() {
    Route r = stack.peek();
    switch (r.name) {
      case START:
        start();
        break;
      case HISTORY:
        history();
        break;
      case DETAILS:
        for (Turn t : records.items)
          if (t.id.equals(r.id)) {
            summary(t);
            return;
          }
        back();
        break;
      case CHART:
        anchorId = r.id;
        period = r.period;
        new Analysis(this, new Journal(records.items), records.unreadable).render();
        break;
    }
  }

  private void start() {
    LinearLayout p = page();
    LinearLayout bar = ui.bar(p, "Scorelog", null);
    ui.add(bar, ui.btn("Historiek", HISTORY, 0, TEAL, () -> go(Screen.HISTORY, null)), WRAP, 48);
    LinearLayout body = ui.scroll(p);
    body.setGravity(Gravity.CENTER_VERTICAL);
    ui.line(body, ui.label("Nieuwe sessie", 30, INK, true));
    ui.gap(body, 6);
    ui.line(
        body,
        ui.label(
            "Plaats (x, y)-punten op 2D-ringdiagrammen voor exacte scoring en clusteranalyse.",
            15,
            SUB,
            false));
    ui.gap(body, 20);
    ui.line(body, ui.primary("BR50 · 2D-diagram (25 vakken)", () -> diagram(new Turn(Variant.BR50))));
    ui.gap(body, 10);
    ui.line(
        body,
        ui.btn("ISSF · 2D-ringdiagram", PLUS, PALE, TEAL, () -> diagram(new Turn(Variant.ISSF))));
    ui.gap(body, 14);
    LinearLayout manualRow = ui.line(body, ui.row());
    TextView brNum =
        ui.flex(manualRow, ui.btn("BR50 cijfers", PEN, WHITE, SUB, () -> scores(new Turn(Variant.BR50))));
    ui.ripple(brNum, WHITE, 12, LINE);
    brNum.setTextSize(14);
    ui.gap(manualRow, 8);
    TextView issfNum =
        ui.flex(manualRow, ui.btn("ISSF cijfers", PEN, WHITE, SUB, () -> scores(new Turn(Variant.ISSF))));
    ui.ripple(issfNum, WHITE, 12, LINE);
    issfNum.setTextSize(14);
    ui.gap(body, 16);
    ui.line(body, ui.link("Evolutie", () -> go(Screen.CHART, null)));
    ui.line(p, ui.centered("Alleen op dit toestel", 14, SUB, false)).setMinHeight(ui.dp(48));
  }

  private void history() {
    LinearLayout p = page();
    LinearLayout bar = ui.bar(p, "Historiek", this::back);
    ui.add(bar, ui.link("Evolutie", () -> go(Screen.CHART, null)), WRAP, 48);
    LinearLayout b = ui.scroll(p);
    if (records.unreadable > 0)
      ui.line(b, ui.label("Enkele sessies konden niet worden gelezen.", 15, WARN, false));
    if (records.items.isEmpty()) {
      ui.line(b, ui.label("Nog geen opgeslagen sessies", 19, INK, true));
      ui.line(b, ui.link("Nieuwe sessie", this::home));
      return;
    }
    addRows(b, 0);
  }

  private void addRows(LinearLayout b, int first) {
    int end = Math.min(first + 30, records.items.size());
    for (int index = first; index < end; index++) {
      Turn item = records.items.get(index);
      Ledger result = Ledger.stored(item);
      LinearLayout row = ui.line(b, ui.col());
      ui.pad(row, 15, 12, 12);
      ui.ripple(row, WHITE, 16, LINE);
      row.setFocusable(true);
      row.setOnClickListener(v -> openRecord(item.id));
      ui.line(
          row,
          ui.label(
              item.hasGeometry() ? item.scores.geometry.profile.title : item.variant.title(),
              17,
              INK,
              true));
      ui.line(row, ui.label(stamp(item), 14, SUB, false));
      ui.gap(row, 5);
      ui.line(row, ui.label(result.shortLabel(), 16, result.complete() ? TEAL : SUB, true));
      if (item.hasGeometry()) {
        ClusterAnalyzer.SheetAnalysis ca = ClusterAnalyzer.analyzeSheet(item.scores.geometry);
        StringBuilder meta = new StringBuilder();
        meta.append(ca.score.totalPoints).append(" punten");
        if (ca.score.innerTenCount > 0) meta.append(" · ").append(ca.score.innerTenCount).append("X");
        if (ca.overall.inclusive.hasSpread()) {
          meta.append(" · ES ")
              .append(TargetGeometry.formatFixed(ca.overall.inclusive.extremeSpreadCenterMm, 1))
              .append(" mm");
          meta.append(" · MR ")
              .append(TargetGeometry.formatFixed(ca.overall.inclusive.meanRadiusMm, 1))
              .append(" mm");
        }
        if (ca.overall.hasOutliers()) {
          meta.append(" · ").append(ca.overall.outliers.size()).append(" uitschieter");
        }
        ui.gap(row, 3);
        ui.line(row, ui.label(meta.toString(), 13, SUB, false));
      }
      ui.gap(b, 9);
    }
    if (end < records.items.size()) {
      TextView more = ui.line(b, ui.link("Meer sessies", () -> {}));
      more.setOnClickListener(
          v -> {
            b.removeView(more);
            addRows(b, end);
          });
    }
  }

  private void summary(Turn t) {
    Ledger result = Ledger.stored(t);
    ClusterAnalyzer.SheetAnalysis geomAnalysis =
        t.hasGeometry() ? ClusterAnalyzer.analyzeSheet(t.scores.geometry) : null;

    LinearLayout p = page(), bar = ui.bar(p, "Sessieoverzicht", this::back);
    ui.add(bar, ui.link("Evolutie", () -> go(Screen.CHART, t.id)), WRAP, 48);
    LinearLayout b = ui.scroll(p);
    ui.line(
        b,
        ui.title(
            t.hasGeometry() ? t.scores.geometry.profile.title : t.variant.title()));
    ui.line(b, ui.label(stamp(t), 14, SUB, false));
    ui.gap(b, 14);
    LinearLayout card = ui.line(b, ui.col());
    ui.card(card, WHITE, 18, LINE);
    ui.pad(card, 17, 15, 15);
    ui.line(card, ui.label(result.sourceTitle(), 17, INK, true));
    if (result.total != null || result.page.filled > 0) {
      String bigScore = result.complete() ? result.amount() : result.subtotal();
      if (geomAnalysis != null && geomAnalysis.score.innerTenCount > 0) {
        bigScore = bigScore + " (" + geomAnalysis.score.innerTenCount + "X)";
      }
      ui.line(card, ui.label(bigScore, 34, TEAL, true));
      String max =
          result.maximum == null ? "maximum onbekend" : "max. " + Scores.local(result.maximum);
      ui.line(
          card,
          ui.label((result.complete() ? "Compleet" : "Onvolledig") + " · " + max, 15, SUB, false));
    }
    if (geomAnalysis != null) {
      ui.gap(card, 6);
      ui.line(
          card,
          ui.label(
              geomAnalysis.geometry.edgeMode.label
                  + " · Ø "
                  + TargetGeometry.formatExact(geomAnalysis.geometry.pointDiameterMm)
                  + " mm · "
                  + geomAnalysis.score.totalPoints
                  + " punten"
                  + (geomAnalysis.score.edgeAffectedCount > 0
                      ? " · " + geomAnalysis.score.edgeAffectedCount + " randcontact"
                      : ""),
              13,
              SUB,
              false));
    }
    if (result.boxes) {
      BoxReport report = new BoxReport(t);
      if (report.subtotal != null) {
        ui.gap(card, 6);
        ui.line(
            card,
            ui.label(
                report.own == null
                    ? report.sumCaption()
                    : "Vakken samen " + report.subtotal + " · eigen eindscore telt",
                15,
                INK,
                true));
      }
      ui.gap(card, 8);
      ui.line(
          card,
          ui.label(report.filled + " / 25 ingevuld · " + report.open + " open", 15, SUB, false));
    }

    // Primary edit actions: 2D diagram + manual numbers
    ui.gap(b, 10);
    LinearLayout editRow = ui.line(b, ui.row());
    ui.flex(
        editRow,
        ui.primary(
            t.hasGeometry() ? "2D-diagram aanpassen" : "2D-diagram openen", () -> diagram(t)));
    ui.gap(editRow, 8);
    TextView numBtn =
        ui.add(
            editRow,
            ui.btn("Cijfers", PEN, WHITE, TEAL, () -> scores(t)),
            WRAP,
            56);
    ui.ripple(numBtn, WHITE, 14, LINE);

    // Full 2D cluster analysis dashboard when coordinates exist
    if (geomAnalysis != null) {
      ClusterPanel.render(this, b, geomAnalysis);
    }

    if (result.boxes) {
      ui.gap(b, 12);
      BoxReport report = new BoxReport(t);
      BoxTable.show(this, b, t, report);
    }
    ui.gap(b, 18);
    ui.line(b, ui.btn("Sessie verwijderen", BIN, 0, RED, () -> confirm(t)));
    homeLink(p);
  }
}
