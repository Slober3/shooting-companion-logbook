package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;
import static org.scorelog.manual.Ui.*;

import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Numeric reading order, independent of any card layout. The table is read-only. */
final class BoxTable {
  static final int TINT = 0xffe2f2eb;
  static final int OPEN = 0xffeef0ed;

  static int ink(String number) {
    return number == null ? SUB : "0".equals(number) ? WARN : TEAL;
  }

  static int background(String number) {
    return number == null ? OPEN : "0".equals(number) ? CREAM : TINT;
  }

  static void show(MainActivity a, LinearLayout parent, Turn t, BoxReport report) {
    Ui ui = a.ui;
    LinearLayout heading = ui.line(parent, ui.row());
    TextView title = ui.flex(heading, ui.label("Vakscores", 17, INK, true));
    title.setAccessibilityHeading(true);
    String action =
        report.filled > 0
            ? "Vakken aanpassen"
            : report.own == null ? "Score invullen" : "Vakken invullen";
    TextView edit = ui.add(heading, ui.link(action, () -> a.scores(t)), WRAP, WRAP);
    ui.pad(edit, 8, 6, 6);
    edit.setTextSize(15);
    if (report.filled == 0) {
      String message =
          report.missingBreakdown
              ? "Geen uitsplitsing per vak beschikbaar."
              : "Alle vakken staan nog open.";
      ui.line(parent, ui.label(message, 15, SUB, false));
      return;
    }
    int columns = 5;
    float scale = a.getResources().getConfiguration().fontScale;
    int widest = 0;
    for (int i = 0; i < CELLS; i++) {
      String n = report.value(i);
      if (n != null) widest = Math.max(widest, n.length());
    }
    if (scale > 1.25f || widest > 5) columns = 3;
    if (scale > 1.6f || widest > 8) columns = 2;
    for (int start = 0; start < CELLS; start += columns) {
      LinearLayout line = ui.line(parent, ui.row());
      for (int i = start; i < start + columns; i++) {
        if (i > start) ui.gap(line, 5);
        LinearLayout cell = ui.flex(line, ui.col());
        if (i >= CELLS) continue;
        String n = report.value(i);
        ui.card(cell, background(n), 9, 0);
        ui.pad(cell, 5, 3, 4);
        cell.setMinimumHeight(ui.dp(43));
        cell.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        cell.setScreenReaderFocusable(true);
        cell.setContentDescription(report.description(i));
        cell.setTag("vak-" + (i + 1));
        TextView index = ui.line(cell, ui.label(String.valueOf(i + 1), 12, SUB, true));
        index.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        TextView amount =
            ui.line(cell, ui.centered(n == null ? "–" : Scores.local(n), 17, ink(n), true));
        amount.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        amount.setGravity(Gravity.CENTER);
        amount.setSingleLine(true);
        amount.setHorizontallyScrolling(false);
        amount.setMinHeight(ui.dp(22));
        amount.setAutoSizeTextTypeUniformWithConfiguration(
            12, 17, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
      }
      ui.gap(parent, 5);
    }
    LinearLayout key = ui.line(parent, ui.row());
    ui.pad(key, 0, 3, 4);
    ui.add(key, ui.label("–  open", 14, SUB, false), WRAP, WRAP);
    ui.flex(key, ui.centered("0  telt mee", 14, WARN, true));
    TextView counted = ui.add(key, ui.label("Eén score per vak", 14, TEAL, true), WRAP, WRAP);
    counted.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
    counted.setContentDescription("Eén score per wedstrijdvak");
  }

  private BoxTable() {}
}
