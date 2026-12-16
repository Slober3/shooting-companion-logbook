package org.scorelog.klassiek;

import static org.scorelog.klassiek.Logbook.*;
import static org.scorelog.klassiek.Ui.*;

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
  private boolean selecting;
  private int historyLimit = 30;
  private final Set<String> selected = new HashSet<>();
  private List<Turn> recentlyRemoved = Collections.emptyList();
  private ScoreSheet form;
  private boolean busy;
  private final ArrayDeque<Route> stack = new ArrayDeque<>();
  private Archive.Records records;

  private final Runnable forget =
      () -> {
        recentlyRemoved = Collections.emptyList();
        if (!isDestroyed() && !busy && records != null && stack.peek().name == Screen.HISTORY)
          draw();
      };

  private enum Screen {
    START,
    HISTORY,
    DETAILS,
    SAVED
  }

  private static final class Route {
    final Screen name;
    final String id;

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
          stack.push(r);
        }
    }
    load();
  }

  @Override
  protected void onSaveInstanceState(Bundle state) {
    super.onSaveInstanceState(state);
    ArrayList<String> names = new ArrayList<>();
    for (Iterator<Route> it = stack.descendingIterator(); it.hasNext(); ) {
      Route route = it.next();
      if (route.name != Screen.START)
        names.add(route.name.name() + "/" + (route.id == null ? "" : route.id));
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
    root.removeCallbacks(forget);
    if (form != null && form.isShowing()) form.dismiss();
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

  private LinearLayout page() {
    root.removeAllViews();
    LinearLayout p = ui.col();
    root.addView(p, new FrameLayout.LayoutParams(FILL, FILL));
    return p;
  }

  private void homeLink(LinearLayout p) {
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
    if (busy || form != null && form.isShowing()) return;
    form = new ScoreSheet(this, t);
    form.show();
  }

  boolean applyScores(Turn t, Scores next) {
    if (busy) return false;
    // A retry can show edited values after an interrupted write. Only the stored row proves
    // equality.
    if (t.saved > 0) {
      for (Turn stored : records.items)
        if (stored.id.equals(t.id) && stored.saved == t.saved && stored.scores.same(next))
          return true;
    }
    write(
        () -> files.save(t, next),
        updated -> {
          records.items.removeIf(item -> item.id.equals(t.id));
          records.items.add(0, updated);
          if (t.saved == 0) stack.push(new Route(Screen.SAVED, t.id));
          else Toast.makeText(this, "Sessie opgeslagen", Toast.LENGTH_SHORT).show();
        },
        () -> scores(new Turn(t.id, t.day, t.variant, t.firstSaved, t.saved, next)));
    return true;
  }

  private void home() {
    if (busy) return;
    selecting = false;
    selected.clear();
    recentlyRemoved = Collections.emptyList();
    root.removeCallbacks(forget);
    stack.clear();
    stack.push(new Route(Screen.START, null));
    draw();
  }

  private void go(Screen name, String id) {
    if (busy) return;
    if (name == Screen.HISTORY) historyLimit = 30;
    stack.push(new Route(name, id));
    draw();
  }

  private void openRecord(String id) {
    if (busy) return;
    if (stack.peek().name == Screen.SAVED) stack.pop();
    go(Screen.DETAILS, id);
  }

  private void back() {
    if (busy) return;
    if (selecting) {
      selected.clear();
      selecting = false;
      draw();
    } else if (stack.size() < 2 || records == null) finish();
    else {
      stack.pop();
      draw();
    }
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
      case SAVED:
      case DETAILS:
        for (Turn t : records.items)
          if (t.id.equals(r.id)) {
            if (r.name == Screen.SAVED) saved(t);
            else summary(t);
            return;
          }
        back();
    }
  }

  private void start() {
    LinearLayout p = page();
    LinearLayout top = ui.line(p, ui.row());
    ui.pad(top, 16, 8, 8);
    TextView brand = ui.flex(top, ui.title(getString(R.string.name)));
    brand.setTextSize(ui.compact() ? 16 : 18);
    ui.add(top, ui.btn("Historiek", HISTORY, 0, TEAL, () -> go(Screen.HISTORY, null)), WRAP, 48);

    LinearLayout body = ui.scroll(p);
    body.setGravity(Gravity.CENTER);
    ui.pad(body, 20, 24, 14);
    if (!ui.landscape()) {
      int hero = getResources().getConfiguration().screenHeightDp < 700 ? 82 : 112;
      ui.add(body, new Paper(this, Paper.Kind.STACK), hero, hero);
      ui.gap(body, 20);
    }
    TextView headline = ui.line(body, ui.centered("Nieuwe sessie", 28, INK, true));
    headline.setLetterSpacing(-.014f);
    headline.setAccessibilityHeading(true);
    ui.gap(body, 23);
    // The manual edition has one mode. Its label is intentionally not a tab.
    TextView mode = ui.line(body, ui.centered("Alleen score", 15, TEAL, true));
    mode.setMinimumHeight(ui.dp(56));
    ui.card(mode, 0xffe6ebe6, 17, 0);
    ui.gap(body, 20);
    option(body, Variant.ISSF);
    ui.gap(body, 12);
    option(body, Variant.BR50);
    ui.gap(body, 12);
    ui.line(body, ui.centered("Neem de score over van je blad.", 14, SUB, false));

    LinearLayout foot = ui.line(p, ui.row());
    foot.setGravity(Gravity.CENTER);
    TextView privateLabel =
        ui.add(foot, ui.centered("Alleen op dit toestel", 13, SUB, false), WRAP, 56);
    privateLabel.setCompoundDrawables(ui.glyph(LOCK, SUB, 16), null, null, null);
    privateLabel.setCompoundDrawablePadding(ui.dp(6));
  }

  private void option(LinearLayout body, Variant type) {
    boolean single = type == Variant.ISSF;
    LinearLayout item = ui.line(body, ui.row());
    ui.ripple(item, WHITE, 20, LINE);
    ui.pad(item, 14, 14, 14);
    item.setFocusable(true);
    item.setOnClickListener(v -> scores(new Turn(type)));
    item.setContentDescription(type.title() + (single ? ", voorlopige keuze" : ", 25 vakken"));
    int size = ui.compact() ? 56 : 72;
    ui.add(item, new Paper(this, single ? Paper.Kind.SINGLE : Paper.Kind.FIELDS), size, size);
    ui.gap(item, ui.compact() ? 10 : 16);
    LinearLayout label = ui.flex(item, ui.col());
    ui.line(label, ui.label(single ? "ISSF" : "BR50", 20, INK, true));
    ui.gap(label, 4);
    ui.line(label, ui.label(single ? "50 m geweer" : "België  ·  25 vakken", 15, SUB, false));
    if (single) {
      ui.gap(label, 5);
      TextView tag = ui.add(label, ui.label("Voorlopige keuze", 12, 0xff79532f, true), WRAP, WRAP);
      ui.pad(tag, 6, 3, 3);
      ui.card(tag, 0xfffbefd9, 5, 0);
    }
    ui.add(item, ui.symbol(NEXT, TEAL, 22), 22, 26);
  }

  private void saved(Turn t) {
    Ledger l = Ledger.stored(t);
    LinearLayout body = ui.scroll(page());
    ui.pad(body, 22, 16, 16);
    body.setGravity(Gravity.CENTER);
    ImageView tick = ui.add(body, ui.symbol(CHECK, TEAL, 32), 54, 54);
    ui.card(tick, PALE, 28, 0);
    ui.gap(body, 14);
    TextView title = ui.line(body, ui.centered("Sessie opgeslagen", 28, INK, true));
    title.setLetterSpacing(-.02f);
    title.setAccessibilityHeading(true);
    ui.gap(body, 22);
    LinearLayout card = ui.line(body, ui.col());
    ui.card(card, WHITE, 20, LINE);
    ui.pad(card, 16, 16, 18);
    LinearLayout row = ui.line(card, ui.row());
    ui.ripple(row, 0, 12, 0);
    row.setOnClickListener(v -> openRecord(t.id));
    row.setFocusable(true);
    ImageView mark = ui.add(row, ui.symbol(PEN, TEAL, 22), 54, 54);
    ui.card(mark, FAINT, 11, 0);
    ui.gap(row, 12);
    LinearLayout info = ui.flex(row, ui.col());
    ui.line(info, ui.label(t.variant.title(), 16, INK, true));
    ui.gap(info, 4);
    ui.line(info, ui.label(DAY.format(LocalDate.parse(t.day)), 14, SUB, false));
    ui.add(row, ui.symbol(NEXT, TEAL, 20), 24, 24);
    ui.gap(card, 13);
    ui.divider(card);
    ui.gap(card, 16);
    if (l.complete()) {
      ui.line(card, ui.centered(l.source.label, 16, INK, true));
      ui.gap(card, 4);
      ui.line(card, ui.centered(l.amount(), 44, TEAL, true));
      String detail =
          l.boxes
              ? (l.source == Ledger.Source.MANUAL && l.page.filled > 0
                  ? "Vakken " + l.subtotal() + " · eindscore telt"
                  : l.page.filled == CELLS ? "25/25 wedstrijdvakken" : "")
              : "";
      if (l.maximum != null)
        detail += (detail.isEmpty() ? "" : " · ") + "max. " + Scores.local(l.maximum);
      if (!detail.isEmpty()) {
        ui.gap(card, 6);
        ui.line(card, ui.centered(detail, 14, SUB, false));
      }
    } else if (l.source == Ledger.Source.PARTIAL) {
      ui.line(card, ui.centered("Onvolledig", 20, WARN, true));
      ui.gap(card, 6);
      ui.line(card, ui.centered(l.count() + " · deelscore " + l.subtotal(), 14, SUB, false));
    } else ui.line(card, ui.centered(l.source.label, 20, INK, true));
    ui.gap(body, 22);
    ui.line(body, ui.primary("Nieuwe sessie", this::home));
    ui.gap(body, 9);
    homeLink(body);
  }

  private void summary(Turn t) {
    Ledger result = Ledger.stored(t);
    LinearLayout p = page();
    ui.bar(p, "Sessieoverzicht", this::back);
    LinearLayout b = ui.scroll(p);
    ui.line(b, ui.title(t.variant.title()));
    ui.gap(b, 4);
    ui.line(b, ui.label(stamp(t), 15, SUB, false));
    ui.gap(b, 18);
    LinearLayout card = ui.line(b, ui.col());
    ui.card(card, WHITE, 18, LINE);
    ui.pad(card, 19, 18, 18);
    if (result.source == Ledger.Source.EMPTY) {
      ui.line(card, ui.label(result.source.label, 20, INK, true));
    } else {
      ui.line(card, ui.label(result.source.label, 16, INK, true));
      ui.gap(card, 5);
      ui.line(
          card,
          ui.label(
              result.complete() ? result.amount() : result.subtotal(),
              44,
              result.complete() ? TEAL : INK,
              true));
      ui.gap(card, 7);
      String max =
          result.maximum == null ? "maximum onbekend" : "max. " + Scores.local(result.maximum);
      ui.line(
          card,
          ui.label(
              result.complete() ? "Compleet · " + max : "Onvolledig · geen eindscore",
              14,
              result.complete() ? SUB : WARN,
              false));
      if (result.boxes && result.source == Ledger.Source.MANUAL && result.page.filled > 0) {
        ui.gap(card, 6);
        ui.line(
            card, ui.label("Vakken " + result.subtotal() + " · eindscore telt", 14, SUB, false));
      }
    }
    if (result.boxes) {
      ui.gap(card, 18);
      LinearLayout line = ui.line(card, ui.row());
      ui.flex(line, ui.label("Ingevulde vakken", 15, INK, false));
      ui.add(line, ui.label(result.page.filled + " / " + CELLS, 15, INK, true), WRAP, WRAP);
      ui.gap(card, 8);
      LinearLayout track = ui.add(card, ui.row(), FILL, 8);
      ui.card(track, 0xffe4eae7, 5, 0);
      track.setWeightSum(CELLS);
      if (result.page.filled > 0) {
        View fill = ui.add(track, new View(this), 0, FILL, result.page.filled);
        ui.card(fill, 0xff58736e, 5, 0);
      }
    }
    ui.gap(b, 12);
    TextView change = ui.line(b, ui.btn("Score en details", null, WHITE, TEAL, () -> scores(t)));
    change.setMinHeight(ui.dp(54));
    ui.pad(change, 16, 10, 10);
    change.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
    change.setCompoundDrawables(null, null, ui.glyph(NEXT, TEAL, 20), null);
    ui.ripple(change, WHITE, 18, LINE);
    homeLink(p);
  }

  private void history() {
    LinearLayout p = page();
    boolean empty = records.items.isEmpty();
    if (selecting) {
      LinearLayout top = ui.bar(p, selected.size() + " gekozen", this::back);
      ui.add(top, ui.link("Annuleren", this::back), WRAP, 48);
    } else {
      LinearLayout top = ui.bar(p, "Historiek", this::back);
      if (!empty)
        ui.add(
            top,
            ui.link(
                "Selecteren",
                () -> {
                  selecting = true;
                  draw();
                }),
            WRAP,
            48);
    }
    LinearLayout b = ui.scroll(p);
    ui.pad(b, 16, 4, 20);
    if (records.unreadable > 0)
      ui.line(b, ui.label("Enkele sessies konden niet worden gelezen.", 15, WARN, false));
    if (empty) {
      b.setGravity(Gravity.CENTER);
      ui.line(b, ui.centered("Nog geen sessies", 23, INK, true));
      ui.gap(b, 8);
      ui.line(b, ui.centered("Bewaarde sessies verschijnen hier.", 16, SUB, false));
      ui.gap(b, 20);
      ui.line(b, ui.primary("Nieuwe sessie", this::home));
    } else {
      ui.add(b, ui.tag("LAATST BEWAARD", SUB), FILL, 48);
      ui.gap(b, 5);
      for (int i = 0; i < Math.min(historyLimit, records.items.size()); i++)
        historyRow(b, records.items.get(i));
      if (records.items.size() > historyLimit)
        ui.line(
            b,
            ui.link(
                "Meer sessies",
                () -> {
                  historyLimit += 30;
                  draw();
                }));
    }
    if (selecting) {
      TextView remove =
          ui.line(p, ui.btn("Verwijderen (" + selected.size() + ")", BIN, 0, RED, this::confirm));
      remove.setEnabled(!selected.isEmpty());
      remove.setAlpha(remove.isEnabled() ? 1f : .55f);
    } else if (!recentlyRemoved.isEmpty()) {
      List<Turn> batch = recentlyRemoved;
      LinearLayout undo = ui.line(p, ui.row());
      undo.setBackgroundColor(PALE);
      ui.pad(undo, 14, 5, 5);
      ui.flex(
          undo, ui.label(number(batch.size(), "sessie", "sessies") + " verwijderd", 15, INK, true));
      ui.add(undo, ui.link("Ongedaan", () -> changeSelection(batch, true)), WRAP, 48);
    }
  }

  private void historyRow(LinearLayout b, Turn t) {
    Ledger l = Ledger.stored(t);
    boolean checked = selected.contains(t.id);
    LinearLayout row = ui.line(b, ui.row());
    ui.pad(row, 12, 12, 12);
    ui.ripple(row, checked ? PALE : WHITE, 20, checked ? TEAL : LINE);
    row.setFocusable(true);
    row.setOnClickListener(
        v -> {
          if (selecting) toggle(t);
          else openRecord(t.id);
        });
    row.setOnLongClickListener(
        v -> {
          toggle(t);
          return true;
        });
    ImageView pen =
        ui.add(row, ui.symbol(checked ? CHECK : PEN, checked ? WHITE : TEAL, 22), 62, 68);
    ui.card(pen, checked ? TEAL : PALE, 12, 0);
    ui.gap(row, 13);
    LinearLayout text = ui.flex(row, ui.col());
    ui.line(text, ui.label(t.variant.title(), 16, INK, true));
    ui.gap(text, 4);
    ui.line(text, ui.label(stamp(t), 13, SUB, false));
    ui.gap(text, 4);
    ui.line(text, ui.label("Alleen score", 13, SUB, false));
    ui.gap(text, 4);
    String caption =
        l.source == Ledger.Source.PARTIAL ? "Onvolledig · " + l.count() : l.shortLabel();
    ui.line(
        text,
        ui.label(
            caption,
            14,
            l.source == Ledger.Source.PARTIAL ? WARN : l.complete() ? TEAL : SUB,
            true));
    if (selecting) {
      CheckBox box = ui.add(row, new CheckBox(this), 32, 48);
      box.setChecked(checked);
      box.setFocusable(false);
      box.setClickable(false);
      box.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
      row.setSelected(checked);
    } else ui.add(row, ui.symbol(NEXT, SUB, 18), 24, 24);
    ui.gap(b, 12);
  }

  private void toggle(Turn t) {
    selecting = true;
    if (!selected.add(t.id)) selected.remove(t.id);
    draw();
  }

  private void confirm() {
    if (busy || selected.isEmpty()) return;
    List<Turn> batch = new ArrayList<>();
    for (Turn t : records.items) if (selected.contains(t.id)) batch.add(t);
    if (batch.size() != selected.size()) return;
    new AlertDialog.Builder(this)
        .setTitle(number(batch.size(), "sessie", "sessies") + " verwijderen?")
        .setMessage("Alleen de geselecteerde sessies verdwijnen uit Historiek.")
        .setNegativeButton("Annuleren", null)
        .setPositiveButton("Verwijderen", (d, which) -> changeSelection(batch, false))
        .show();
  }

  private void changeSelection(List<Turn> batch, boolean restore) {
    if (busy || batch.isEmpty() || (restore && batch != recentlyRemoved)) return;
    root.removeCallbacks(forget);
    write(
        () -> {
          files.changeSelection(batch, restore);
          return batch;
        },
        changed -> {
          if (restore) {
            records.items.addAll(changed);
            records.items.sort(
                Comparator.comparingLong((Turn t) -> t.saved).reversed().thenComparing(t -> t.id));
            recentlyRemoved = Collections.emptyList();
          } else {
            records.items.removeAll(changed);
            recentlyRemoved = changed;
            root.postDelayed(forget, 9000);
          }
          selecting = false;
          selected.clear();
        },
        () -> {
          if (!recentlyRemoved.isEmpty()) root.postDelayed(forget, 9000);
        });
  }
}
