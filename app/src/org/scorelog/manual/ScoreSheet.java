package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;
import static org.scorelog.manual.Ui.*;

import android.app.Dialog;
import android.os.Bundle;
import android.text.*;
import android.view.*;
import android.view.inputmethod.*;
import android.widget.*;
import java.math.BigDecimal;

/** Cancelable local transcription. The footer previews exactly what a save will retain. */
final class ScoreSheet extends Dialog {
  private final MainActivity a;
  private final Turn target;
  private final boolean grid;
  private boolean shortGrid;
  private final Ui ui;
  private final EditText[] cells = new EditText[CELLS];
  private EditText total, maximum;
  private TextView sum, note, take, help, activeField, commit, dismissAction;
  private boolean submitted;
  private final boolean create;
  private String proposal;
  private final TextWatcher watch =
      new TextWatcher() {
        public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

        public void onTextChanged(CharSequence s, int start, int before, int count) {}

        public void afterTextChanged(Editable s) {
          refresh();
        }
      };

  ScoreSheet(MainActivity a, Turn target) {
    super(a, R.style.App);
    this.a = a;
    this.target = target;
    this.create = target.saved == 0;
    this.grid = target.variant == Variant.BR50;
    this.ui = a.ui;
    setOwnerActivity(a);
  }

  @Override
  protected void onCreate(Bundle state) {
    super.onCreate(state);
    LinearLayout p = ui.col();
    p.setBackgroundColor(BG);
    p.setGravity(Gravity.TOP);
    getWindow()
        .setSoftInputMode(
            WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
                | WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN);
    p.setOnApplyWindowInsetsListener(
        (v, i) -> {
          v.setPadding(
              i.getSystemWindowInsetLeft(), i.getSystemWindowInsetTop(),
              i.getSystemWindowInsetRight(), i.getSystemWindowInsetBottom());
          return i;
        });
    setContentView(p);
    getWindow().setLayout(FILL, FILL);
    LinearLayout header = ui.bar(p, "Score overnemen", this::cancel);
    TextView toDiagram =
        ui.add(
            header,
            ui.btn(
                "2D",
                null,
                PALE,
                TEAL,
                () -> {
                  dismiss();
                  a.diagram(target);
                }),
            WRAP,
            44);
    toDiagram.setTextSize(14);
    if (grid) {
      TextView title = (TextView) header.getChildAt(1);
      if (ui.compact()) title.setTextSize(17);
      activeField = ui.add(header, ui.label("", 14, TEAL, true), WRAP, WRAP);
      ui.pad(activeField, 8, 7, 7);
      ui.card(activeField, PALE, 10, 0);
      activeField.setVisibility(View.GONE);
    }
    LinearLayout body = ui.scroll(p);
    float fontScale = a.getResources().getConfiguration().fontScale;
    shortGrid = grid && fontScale <= 1.1f;
    ui.pad(body, ui.compact() ? 12 : 18, shortGrid ? 2 : 6, shortGrid ? 2 : 8);
    if (!shortGrid) {
      ui.line(body, ui.tag(target.variant.title(), SUB));
      ui.gap(body, 11);
    }

    LinearLayout values = ui.line(body, ui.row());
    LinearLayout left = ui.flex(values, ui.col());
    total = field(left, "Eindscore", target.scores.total, true);
    total.setHint("Eigen score");
    ui.gap(values, 12);
    LinearLayout right = ui.flex(values, ui.col());
    maximum = field(right, "Maximum", target.scores.maximum, true);
    maximum.setHint("Onbekend");
    connect(total, maximum);
    if (!shortGrid) ui.gap(body, 7);
    help = ui.line(body, ui.label("", 14, SUB, false));
    if (shortGrid) help.setVisibility(View.GONE);
    if (grid) {
      ui.gap(body, shortGrid ? 8 : 13);
      LinearLayout label = ui.line(body, ui.row());
      ui.flex(
          label,
          ui.label(
              shortGrid ? "BR50 · 25 vakken" : "Wedstrijdvakken", shortGrid ? 16 : 17, INK, true));
      ui.add(label, ui.label("–  open   ·   0 telt", 14, SUB, false), WRAP, WRAP)
          .setContentDescription("Een streepje is open. Nul is een ingevoerde waarde.");
      ui.gap(body, 4);
      ui.line(
          body, ui.label("Eén score per vak. Nieuwe invoer vervangt de vorige.", 14, SUB, false));
      ui.gap(body, 9);
      for (int row = 0; row < 5; row++) {
        LinearLayout line = ui.line(body, ui.row());
        for (int col = 0; col < 5; col++) {
          int i = row * 5 + col;
          if (col != 0) ui.gap(line, 6);
          LinearLayout tile = ui.flex(line, ui.col());
          EditText e = field(tile, "Vak " + (i + 1), target.scores.boxes[i], false);
          e.setHint("–");
          cells[i] = e;
          connect(i == 0 ? maximum : cells[i - 1], e);
        }
        ui.gap(body, shortGrid ? 5 : 6);
      }
    }
    if (!grid) ui.gap(body, 20);
    LinearLayout ribbon = ui.line(grid ? p : body, ui.row());
    ui.pad(ribbon, ui.compact() ? 6 : 10, 5, 5);
    if (grid) ribbon.setBackgroundColor(PALE);
    else ui.card(ribbon, PALE, 14, 0);
    ribbon.setMinimumHeight(ui.dp(58));
    LinearLayout bar = ui.flex(ribbon, ui.col());
    // A visible action beside the running sum is the only shortcut to the manual end result.
    take =
        ui.add(
            ribbon,
            ui.btn(
                "Als eindscore",
                null,
                WHITE,
                TEAL,
                () -> {
                  if (proposal != null) {
                    total.setText(Scores.local(proposal));
                    total.requestFocus();
                    total.selectAll();
                  }
                }),
            WRAP,
            48);
    ui.ripple(take, WHITE, 12, LINE);
    ui.pad(take, ui.compact() ? 7 : 11, 3, 3);
    take.setTextSize(14);
    ui.pad(bar, 3, 2, 2);
    sum = ui.line(bar, ui.centered("", 16, TEAL, true));
    sum.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
    note = ui.line(bar, ui.centered("", ui.compact() ? 13 : 14, INK, false));
    ui.pad(note, 0, 3, 0);
    LinearLayout actions = ui.line(p, ui.row());
    ui.pad(actions, 14, 8, 10);
    dismissAction = ui.add(actions, ui.link("Annuleren", this::cancel), WRAP, 52);
    ui.pad(dismissAction, 10, 6, 6);
    ui.gap(actions, 8);
    commit = ui.flex(actions, ui.primary("Opslaan", this::apply));
    ui.pad(commit, 9, 6, 6);
    total.addTextChangedListener(watch);
    maximum.addTextChangedListener(watch);
    if (grid) for (EditText e : cells) e.addTextChangedListener(watch);
    refresh();
  }

  private void connect(EditText before, EditText after) {
    before.setNextFocusForwardId(after.getId());
    before.setImeOptions(EditorInfo.IME_ACTION_NEXT | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
    if (before == total || before == maximum) return;
    // Keyboard navigation moves focus only. It must never fill a skipped field or apply the form.
    before.setImeActionLabel("Volgend vak", EditorInfo.IME_ACTION_NEXT);
    before.setOnEditorActionListener(
        (v, action, event) -> {
          if (event != null
              && (event.getKeyCode() == KeyEvent.KEYCODE_ENTER
                  || event.getKeyCode() == KeyEvent.KEYCODE_NUMPAD_ENTER)) {
            if (event.getAction() != KeyEvent.ACTION_UP) return true;
          } else if (action != EditorInfo.IME_ACTION_NEXT) return false;
          // Replayed events on a previously active key must not advance another field.
          if (!before.hasFocus()) return true;
          after.requestFocus();
          if (after.length() > 0) after.selectAll();
          return true;
        });
  }

  private EditText field(LinearLayout parent, String name, String initial, boolean end) {
    boolean inset = shortGrid && !end;
    TextView label =
        end
            ? ui.label(name, 16, INK, true)
            : ui.centered(name.substring(4), inset ? 12 : 13, SUB, true);
    EditText e = new EditText(a);
    if (inset) {
      FrameLayout tile = ui.add(parent, new FrameLayout(a), FILL, 48);
      tile.addView(e, new FrameLayout.LayoutParams(FILL, FILL));
      FrameLayout.LayoutParams pos =
          new FrameLayout.LayoutParams(WRAP, WRAP, Gravity.TOP | Gravity.START);
      pos.setMargins(ui.dp(6), ui.dp(3), 0, 0);
      label.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
      tile.addView(label, pos);
    } else {
      ui.line(parent, label);
      ui.gap(parent, end ? 5 : 3);
      ui.add(parent, e, FILL, end && !shortGrid ? 52 : 48);
    }
    e.setId(View.generateViewId());
    label.setLabelFor(e.getId());
    e.setContentDescription(name);
    e.setSingleLine(true);
    e.setKeyListener(android.text.method.DigitsKeyListener.getInstance("0123456789,."));
    e.setRawInputType(InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL);
    e.setImeOptions(EditorInfo.IME_ACTION_DONE | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
    e.setMaxLines(1);
    e.setTextColor(INK);
    e.setHintTextColor(SUB);
    e.setTextSize(end ? 17 : 16);
    e.setGravity(end ? Gravity.CENTER_VERTICAL : Gravity.CENTER);
    ui.pad(e, end ? 9 : 1, inset ? 14 : 2, 2);
    ui.card(e, WHITE, 11, 0xff859b95);
    e.setText(Scores.local(initial));
    e.setSelectAllOnFocus(true);
    if (!end) {
      // Reselecting a cell replaces its old value on the next keystroke.
      e.setOnClickListener(
          v -> {
            if (e.hasFocus() && e.length() > 0) e.selectAll();
          });
      e.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO);
    }
    e.setOnFocusChangeListener(
        (v, on) -> {
          if (end) ui.card(e, on ? PALE : WHITE, 11, on ? TEAL : 0xff859b95);
          else paintCell(e);
          if (activeField == null) return;
          if (!on || end) {
            activeField.setVisibility(View.GONE);
          } else {
            activeField.setText(name + " / " + CELLS);
            activeField.setVisibility(View.VISIBLE);
            e.post(
                () -> {
                  if (e.hasFocus())
                    e.requestRectangleOnScreen(
                        new android.graphics.Rect(0, 0, e.getWidth(), e.getHeight()), true);
                });
          }
        });
    return e;
  }

  private void paintCell(EditText e) {
    String text = e.getText().toString();
    String value = null;
    boolean incomplete = false;
    try {
      value = Scores.parse(text);
    } catch (IllegalArgumentException invalid) {
      incomplete = true;
    }
    int bg = incomplete || value == null ? WHITE : BoxTable.background(value);
    int ink = incomplete ? INK : BoxTable.ink(value);
    int border = e.hasFocus() ? TEAL : incomplete || value == null ? 0xff94a69f : bg;
    int state =
        (e.hasFocus() ? 4 : 0) + (incomplete ? 3 : value == null ? 0 : "0".equals(value) ? 1 : 2);
    if (!Integer.valueOf(state).equals(e.getTag())) {
      ui.card(e, bg, 10, border);
      e.setTag(state);
    }
    if (ink != e.getCurrentTextColor()) e.setTextColor(ink);
  }

  private EditText checking;

  private String parse(EditText e) {
    checking = e;
    return Scores.parse(e.getText().toString());
  }

  private Scores input() {
    Scores next = new Scores();
    next.total = parse(total);
    if (grid) for (int i = 0; i < CELLS; i++) next.boxes[i] = parse(cells[i]);
    next.maximum = parse(maximum);
    next.geometry = target.scores.geometry == null ? null : target.scores.geometry.copy();
    if (next.total == null && (!grid || next.filled() == 0)) next.maximum = null;
    if (next.maximum != null) {
      String scored = next.total;
      if (scored == null && next.filled() == CELLS) scored = next.sum();
      if (next.maximum.equals("0")
          || (scored != null && new BigDecimal(scored).compareTo(new BigDecimal(next.maximum)) > 0))
        throw new IllegalArgumentException("Maximum");
    }
    return next;
  }

  private void refresh() {
    proposal = null;
    if (grid) for (EditText cell : cells) paintCell(cell);
    commit.setText("Opslaan");
    dismissAction.setText("Annuleren");
    try {
      Scores proposed = input();
      Ledger l = Ledger.preview(target, proposed);
      boolean defer = create && proposed.empty();
      if (defer) commit.setText("Later invullen");
      if (!create
          && BoxReport.same(target.scores, proposed)
          && !l.complete()
          && maximum.length() == 0) dismissAction.setText("Later invullen");
      String detail = "";
      total.setHint(l.source == Ledger.Source.CARD ? "Som vakken" : "Eigen score");
      help.setText(
          maximum.length() == 0
              ? "Met een maximum kun je scores vergelijken."
              : "Vergelijking per kaarttype en maximum.");
      sum.setText(l.shortLabel());
      if (defer) {
        detail = "Sessie opslaan zonder score";
      } else if (grid && l.source == Ledger.Source.MANUAL) {
        sum.setText("Eigen eindscore " + l.amount() + " telt");
        detail =
            l.page.amount == null
                ? l.count() + " ingevuld"
                : "Vakken samen " + l.subtotal() + " · " + l.page.filled + "/25 ingevuld";
      } else if (grid && l.source == Ledger.Source.CARD) {
        detail = "Som van 25 wedstrijdvakken";
      } else if (grid && l.source == Ledger.Source.PARTIAL && l.page.filled < CELLS) {
        detail = l.count() + " · " + (CELLS - l.page.filled) + " open";
      }
      if (grid
          && l.total == null
          && l.page.amount != null
          && l.page.amount.length() <= 10
          && l.page.amount.split("[.]")[0].length() <= 7) proposal = l.page.amount;
      note.setText(detail);
    } catch (IllegalArgumentException ex) {
      sum.setText("Controleer je invoer");
      note.setText("Maximum".equals(ex.getMessage()) ? "Controleer het maximum." : "");
    }
    note.setVisibility(note.length() > 0 ? View.VISIBLE : View.GONE);
    take.setVisibility(proposal != null ? View.VISIBLE : View.GONE);
    if (proposal != null)
      take.setContentDescription("Neem " + Scores.local(proposal) + " als eindscore");
    sum.setContentDescription(sum.getText() + (note.length() == 0 ? "" : ", " + note.getText()));
    note.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
  }

  private void apply() {
    if (submitted || !isShowing()) return;
    Scores next;
    try {
      next = input();
    } catch (IllegalArgumentException ex) {
      checking.setError(
          "Maximum".equals(ex.getMessage())
              ? "Vul een positief maximum in dat minstens zo hoog is als de score, of laat het"
                  + " leeg."
              : "Gebruik een getal met maximaal twee decimalen.");
      checking.requestFocus();
      return;
    }
    submitted = true;
    if (a.applyScores(target, next)) dismiss();
    else submitted = false;
  }
}
