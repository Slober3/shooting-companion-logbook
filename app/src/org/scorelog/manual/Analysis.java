package org.scorelog.manual;

import static org.scorelog.manual.MainActivity.*;
import static org.scorelog.manual.Ui.*;

import android.app.AlertDialog;
import android.view.*;
import android.widget.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;

final class Analysis {
  private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("d MMM uuuu", NL);
  private static final DateTimeFormatter CLOCK = DateTimeFormatter.ofPattern("HH:mm", NL);
  final MainActivity a;
  final Ui ui;
  final Journal book;
  final int errors;
  Journal.Series series;
  private LinearLayout body;

  Analysis(MainActivity a, Journal book, int errors) {
    this.a = a;
    this.ui = a.ui;
    this.book = book;
    this.errors = errors;
  }

  void render() {
    LinearLayout page = a.page();
    LinearLayout bar = ui.bar(page, "Evolutie", a::back);
    if (book.groups.size() > 1)
      ui.add(bar, ui.btn("Reeksen", DOWN, 0, TEAL, this::choose), WRAP, 48);
    LinearLayout scroll = ui.scroll(page);
    a.homeLink(page);
    scroll.setGravity(Gravity.CENTER_HORIZONTAL);
    ui.pad(scroll, ui.compact() ? 12 : 17, 7, 22);
    body =
        ui.add(
            scroll,
            ui.col(),
            a.getResources().getConfiguration().screenWidthDp > 600 ? 540 : FILL,
            WRAP);
    if (errors != 0)
      ui.line(
          body, ui.label("Enkele sessies zijn onleesbaar en tellen niet mee.", 14, WARN, false));
    Journal.Item focus = book.find(a.anchorId);
    if (focus == null && a.anchorId != null) focus = book.find(null);
    series = new Journal.Series(book, focus, a.period, LocalDate.now());
    if (focus == null) {
      scroll.setGravity(Gravity.CENTER);
      ui.line(body, ui.centered("Nog geen sessies", 24, INK, true));
      ui.gap(body, 10);
      ui.line(
          body,
          ui.centered("Hier zie je je opgeslagen scores per kaart en datum.", 16, SUB, false));
      ui.gap(body, 20);
      ui.line(body, ui.primary("Nieuwe sessie", a::home));
      return;
    }
    a.anchorId = focus.id;
    ui.line(body, ui.label(focus.heading(), 16, INK, true));
    ui.gap(body, 4);
    ui.line(body, ui.label(focus.seriesLabel(), 14, SUB, false));
    ui.gap(body, 14);
    LinearLayout periods = ui.line(body, ui.row());
    ui.card(periods, 0xffe6ebe6, 15, 0);
    ui.pad(periods, 3, 3, 3);
    filter(periods, 0, "Alles");
    filter(periods, 30, "30 d");
    filter(periods, 90, "90 d");
    filter(periods, 365, "365 d");
    if (a.period != 0) {
      ui.gap(body, 8);
      ui.line(
          body,
          ui.centered(series.start.format(DAY) + " – " + series.end.format(DAY), 14, SUB, false));
    }
    ui.gap(body, 14);
    if (series.rows.isEmpty()) {
      message("Geen sessies in deze reeks", "Kies een langere periode of bekijk alle datums.");
      ui.line(
          body,
          ui.link(
              "Alle datums tonen",
              () -> {
                a.period = 0;
                render();
              }));
    } else if (focus.value == null) {
      message(
          number(series.rows.size(), "sessie", "sessies"),
          series.missing + " nog niet gescoord · " + series.partial + " onvolledig");
    } else if (focus.result.maximum == null) {
      message(
          focus.result.amount(),
          "Deze score staat apart. Vul het maximum in bij de sessie om te vergelijken.");
    } else {
      graph();
    }
    if (focus.value != null && !series.open.isEmpty()) {
      ui.gap(body, 10);
      LinearLayout row = ui.line(body, ui.row());
      ui.ripple(row, FAINT, 12, 0);
      row.setMinimumHeight(ui.dp(52));
      ui.pad(row, 12, 8, 8);
      row.setFocusable(true);
      row.setOnClickListener(v -> select(series.open.get(series.open.size() - 1)));
      LinearLayout text = ui.flex(row, ui.col());
      ui.line(text, ui.label("Buiten de berekening", 13, SUB, false));
      ui.gap(text, 2);
      ui.line(
          text,
          ui.label(
              series.partial + " onvolledig · " + series.missing + " nog niet gescoord",
              14,
              INK,
              true));
      arrow(row);
    }
    if (!series.rows.isEmpty()) {
      clusterEvolutionCard();
      ui.gap(body, 18);
      TextView header = ui.line(body, ui.tag("SESSIES · NIEUWSTE EERST", SUB));
      header.setAccessibilityHeading(true);
      ui.gap(body, 8);
      rows(series.rows.size() - 1);
    }
  }

  private void clusterEvolutionCard() {
    List<Logbook.Turn> turns = new ArrayList<>();
    for (Journal.Item item : series.rows) turns.add(item.turn);
    ClusterAnalyzer.MultiSessionSummary summary = ClusterAnalyzer.summarizeSessions(turns);
    if (summary.sessionCount == 0) return;

    ui.gap(body, 12);
    LinearLayout box = ui.line(body, ui.col());
    ui.card(box, WHITE, 16, LINE);
    ui.pad(box, ui.compact() ? 12 : 15, 13, 13);
    ui.line(
        box,
        ui.label(
            "2D-clusteroverzicht ("
                + number(summary.sessionCount, "sessie", "sessies")
                + ")",
            16,
            INK,
            true));
    ui.gap(box, 10);

    LinearLayout metrics = ui.line(box, ui.row());
    stat(
        metrics,
        "Gem. ES (hart)",
        TargetGeometry.formatFixed(summary.meanExtremeSpreadCenterMm, 1) + " mm");
    stat(
        metrics,
        "Gem. ES (incl. Ø)",
        TargetGeometry.formatFixed(summary.meanExtremeSpreadEdgeMm, 1) + " mm");
    stat(
        metrics,
        "Gem. Mean Radius",
        TargetGeometry.formatFixed(summary.meanMeanRadiusMm, 1) + " mm");

    ui.gap(box, 8);
    ui.line(
        box,
        ui.label(
            "Gemiddelde zwaartepunt-afwijking t.o.v. (0, 0): "
                + TargetGeometry.formatFixed(summary.meanCentroidOffsetMm, 2)
                + " mm",
            13,
            SUB,
            false));

    List<String> notes = new ArrayList<>();
    if (summary.sessionsWithOutliers > 0) {
      notes.add(
          "Uitschieters in "
              + summary.sessionsWithOutliers
              + " van "
              + summary.sessionCount
              + " sessies ("
              + summary.totalOutliers
              + " totaal)");
    }
    if (summary.verticalDominantSessions >= 2
        || (summary.sessionCount == 1 && summary.verticalDominantSessions == 1)) {
      notes.add(
          "Terugkerend meer verticale spreiding ("
              + summary.verticalDominantSessions
              + "/"
              + summary.sessionCount
              + " sessies)");
    }
    if (summary.horizontalDominantSessions >= 2
        || (summary.sessionCount == 1 && summary.horizontalDominantSessions == 1)) {
      notes.add(
          "Terugkerend meer horizontale spreiding ("
              + summary.horizontalDominantSessions
              + "/"
              + summary.sessionCount
              + " sessies)");
    }
    if (!notes.isEmpty()) {
      ui.gap(box, 6);
      ui.line(box, ui.label(String.join(" · ", notes), 13, WARN, true));
    }
  }

  private void filter(LinearLayout bar, int days, String title) {
    boolean current = a.period == days;
    TextView chip =
        ui.add(
            bar,
            ui.btn(
                title,
                null,
                current ? TEAL : 0,
                current ? WHITE : INK,
                () -> {
                  if (a.period != days) {
                    a.period = days;
                    render();
                  }
                }),
            0,
            48,
            1);
    chip.setSelected(current);
    chip.setTextSize(15);
    ui.pad(chip, 2, 3, 3);
    chip.setContentDescription(days == 0 ? "Alle datums" : "Laatste " + days + " dagen");
  }

  private void message(String heading, String detail) {
    LinearLayout card = ui.line(body, ui.col());
    ui.card(card, WHITE, 16, LINE);
    ui.pad(card, 16, 20, 20);
    ui.line(card, ui.centered(heading, 23, INK, true));
    ui.gap(card, 8);
    ui.line(card, ui.centered(detail, 15, SUB, false));
  }

  private void graph() {
    LinearLayout box = ui.line(body, ui.col());
    ui.pad(box, ui.compact() ? 12 : 15, 14, 14);
    ui.card(box, WHITE, 18, LINE);
    int n = series.rows.size();
    LinearLayout label = ui.line(box, ui.row());
    ui.flex(label, ui.label(number(n, "sessie", "sessies"), 16, INK, true));
    ui.add(
        label,
        ui.label(
            n == 1 ? "Score " + series.rows.get(0).result.amount() : "Oudste eerst",
            13,
            SUB,
            false),
        WRAP,
        WRAP);
    ui.gap(box, 13);
    ui.add(box, new ScoreChart(a, series), FILL, ui.compact() ? 144 : 162);
    ui.gap(box, 12);
    ui.divider(box);
    ui.gap(box, 12);
    if (n == 1) {
      ui.line(
          box, ui.label("Nog één vergelijkbare score nodig voor een gemiddelde.", 14, SUB, false));
      return;
    }
    LinearLayout metrics = ui.line(box, ui.row());
    stat(metrics, "Gemiddelde", series.mean);
    stat(metrics, "Mediaan", series.median);
    stat(metrics, "Bereik", series.low + "–" + series.high);
  }

  private void stat(LinearLayout row, String name, String value) {
    LinearLayout area = ui.flex(row, ui.col());
    ui.line(area, ui.centered(name, ui.compact() ? 12 : 13, SUB, false));
    ui.gap(area, 4);
    TextView amount = ui.line(area, ui.centered(value, ui.compact() ? 16 : 18, INK, true));
    amount.setMinHeight(ui.dp(23));
    area.setContentDescription(name + " " + value.replace("–", " tot "));
    area.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
    amount.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    area.getChildAt(0).setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
  }

  private void arrow(LinearLayout row) {
    ImageView icon = ui.add(row, new ImageView(a), 22, 28);
    icon.setImageDrawable(ui.glyph(NEXT, TEAL, 18));
  }

  static String stamp(Journal.Item record) {
    return record.day.format(DAY)
        + " · "
        + CLOCK.format(Instant.ofEpochMilli(record.first).atZone(ZoneId.systemDefault()));
  }

  private void rows(int first) {
    int end = Math.max(-1, first - 20);
    for (int i = first; i > end; i--) {
      Journal.Item item = series.rows.get(i);
      boolean selected = item.id.equals(a.anchorId);
      LinearLayout row = ui.line(body, ui.row());
      ui.ripple(row, selected ? PALE : WHITE, 13, selected ? 0 : LINE);
      ui.pad(row, 12, 10, 10);
      row.setMinimumHeight(ui.dp(56));
      row.setFocusable(true);
      row.setOnClickListener(v -> a.openRecord(item.id));
      row.setSelected(selected);
      row.setContentDescription("Sessie openen, " + stamp(item) + ", " + item.result.shortLabel());
      LinearLayout text = ui.flex(row, ui.col());
      ui.line(text, ui.label(stamp(item), 14, INK, true));
      if (item.value == null) {
        ui.gap(text, 4);
        ui.line(
            text,
            ui.label(
                item.result.shortLabel(),
                14,
                item.result.source == Ledger.Source.EMPTY ? SUB : WARN,
                false));
      } else {
        TextView number = ui.add(row, ui.label(item.result.amount(), 18, TEAL, true), WRAP, WRAP);
        number.setMaxWidth(ui.dp(128));
        ui.gap(row, 6);
      }
      arrow(row);
      ui.gap(body, 7);
    }
    if (end >= 0) {
      TextView more = ui.line(body, ui.link("Meer sessies tonen", () -> {}));
      more.setOnClickListener(
          v -> {
            body.removeView(more);
            rows(end);
          });
    }
  }

  private void select(Journal.Item item) {
    a.anchorId = item.id;
    render();
  }

  private void choose() {
    List<Journal.Group> options = new ArrayList<>(book.groups.values());
    Journal.Group current = book.groups.get(series.anchor.key);
    options.remove(current);
    options.add(0, current);
    // A bounded scroll view measures labels at the final dialog width on Android 9 too.
    ScrollView scroll = new ScrollView(a);
    LinearLayout list = ui.col();
    list.setGravity(Gravity.TOP);
    scroll.addView(list, new ScrollView.LayoutParams(FILL, WRAP));
    AlertDialog dialog =
        new AlertDialog.Builder(a)
            .setTitle("Reeks kiezen")
            .setView(scroll)
            .setNegativeButton("Annuleren", null)
            .create();
    choices(list, options, dialog, 0);
    dialog.show();
  }

  private void choices(
      LinearLayout list, List<Journal.Group> options, AlertDialog dialog, int start) {
    int end = Math.min(start + 16, options.size());
    for (int i = start; i < end; i++) {
      Journal.Group group = options.get(i);
      Journal.Item item = group.lead;
      boolean selected = item.key.equals(series.anchor.key);
      LinearLayout row = ui.line(list, ui.col());
      ui.pad(row, 16, 11, 11);
      ui.ripple(row, selected ? PALE : WHITE, 0, 0);
      row.setMinimumHeight(ui.dp(76));
      row.setFocusable(true);
      row.setSelected(selected);
      row.setOnClickListener(
          v -> {
            dialog.dismiss();
            if (!selected) select(item);
          });
      TextView title = ui.line(row, ui.label(item.heading(), 15, INK, true));
      if (selected) {
        title.setCompoundDrawables(null, null, ui.glyph(CHECK, TEAL, 19), null);
        title.setCompoundDrawablePadding(ui.dp(4));
      }
      ui.gap(row, 4);
      ui.line(row, ui.label(item.seriesLabel(), 14, TEAL, true));
      ui.gap(row, 3);
      String meta =
          item.value != null && item.result.maximum == null
              ? stamp(item) + " · " + item.result.amount()
              : number(group.size, "sessie", "sessies");
      ui.line(row, ui.label(meta, 13, SUB, false));
      ui.divider(list);
      row.setContentDescription(
          item.heading()
              + ", "
              + item.seriesLabel()
              + ", "
              + meta
              + (selected ? ", geselecteerd" : ""));
    }
    if (end < options.size()) {
      TextView more = ui.line(list, ui.link("Meer reeksen tonen", () -> {}));
      more.setOnClickListener(
          v -> {
            list.removeView(more);
            choices(list, options, dialog, end);
          });
    }
  }
}
