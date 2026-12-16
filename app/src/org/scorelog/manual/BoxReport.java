package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;

import java.util.Arrays;
import java.util.Objects;

/** Presentation of stored manual fields. The table never mutates the session. */
final class BoxReport {
  private final String[] values;
  final int filled, open;
  final String subtotal, own;
  final boolean missingBreakdown;

  BoxReport(Turn saved) {
    Ledger record = Ledger.stored(saved);
    if (!record.boxes) throw new IllegalArgumentException("Geen wedstrijdvakken");
    values = saved.scores.boxes.clone();
    filled = record.page.filled;
    open = CELLS - filled;
    own = record.source == Ledger.Source.MANUAL ? record.amount() : null;
    subtotal = record.page.amount == null ? null : record.subtotal();
    missingBreakdown = filled == 0 && own != null;
  }

  String value(int index) {
    return values[index];
  }

  String description(int index) {
    String n = values[index];
    return "Vak " + (index + 1) + (n == null ? ", open" : ", " + Scores.local(n) + ", ingevuld");
  }

  /**
   * Small subtotals can show their terms. The displayed amount comes from the same ledger as
   * History.
   */
  String sumCaption() {
    if (subtotal == null) return "";
    if (filled == 1) return "Eén ingevuld vak";
    if (filled <= 5) {
      StringBuilder terms = new StringBuilder();
      for (String v : values)
        if (v != null) {
          if (terms.length() != 0) terms.append(" + ");
          terms.append(Scores.local(v));
        }
      if (terms.length() <= 28) return terms.toString();
    }
    return "Som van " + filled + " ingevulde vakken";
  }

  static boolean same(Scores a, Scores b) {
    boolean sameGeom =
        (a.geometry == null && b.geometry == null)
            || (a.geometry != null && a.geometry.sameAs(b.geometry));
    return Objects.equals(a.total, b.total)
        && Objects.equals(a.maximum, b.maximum)
        && Arrays.equals(a.boxes, b.boxes)
        && sameGeom;
  }
}
