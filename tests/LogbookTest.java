package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

/** Synthetic numbers only. Run with tests/run.sh, without Android on the classpath. */
public final class LogbookTest {
  private static int count;

  static void check(boolean ok, String why) {
    if (!ok) throw new AssertionError(why);
    count++;
  }

  static Turn one(Variant variant, String total, String maximum) {
    Scores value = new Scores();
    value.total = Scores.parse(total);
    value.maximum = Scores.parse(maximum);
    return new Turn(variant).update(value, 1);
  }

  public static void main(String[] args) {
    Turn t = one(Variant.BR50, "", "");
    check(!Ledger.stored(t).complete() && new BoxReport(t).open == 25, "deferred");
    Scores s = t.scores.copy();
    s.boxes[0] = Scores.parse("0,00");
    s.boxes[2] = Scores.parse("9");
    Turn a = t.update(s, 2);
    s.boxes[2] = "8";
    Turn b = a.update(s, 3);
    check(new BoxReport(t).filled == 0 && new BoxReport(a).subtotal.equals("9"), "immutable edits");
    BoxReport report = new BoxReport(b);
    check(
        a.id.equals(b.id)
            && report.filled == 2
            && report.open == 23
            && report.own == null
            && report.subtotal.equals("8"),
        "replace and skip");
    check(report.value(1) == null && report.value(0).equals("0"), "zero versus null");
    s.total = "0";
    s.maximum = "250";
    Turn override = b.update(s, 4);
    check(
        Ledger.stored(override).total.equals("0") && new BoxReport(override).subtotal.equals("8"),
        "override");
    s.total = null;
    Arrays.fill(s.boxes, "1.5");
    Turn complete = b.update(s, 5);
    check(
        Ledger.stored(complete).total.equals("37.5")
            && Ledger.stored(complete).source == Ledger.Source.CARD,
        "complete sum");
    s.boxes[10] = null;
    check(Ledger.preview(complete, s).total == null, "reopen one");
    for (String invalid : new String[] {"1.333", "-1", "??", "1,2.3", "1e3"}) {
      try {
        Scores.parse(invalid);
        throw new AssertionError("accepted " + invalid);
      } catch (IllegalArgumentException expected) {
        count++;
      }
    }
    Turn zero = one(Variant.ISSF, "0", "100");
    Turn value = one(Variant.ISSF, "24,75", "100");
    Turn solo = one(Variant.ISSF, "24,75", "");
    Journal all =
        new Journal(
            Arrays.asList(
                zero,
                value,
                solo,
                one(Variant.ISSF, "1", ""),
                one(Variant.ISSF, "12", "50"),
                one(Variant.ISSF, "", ""),
                override,
                complete));
    Journal.Series known = new Journal.Series(all, all.find(zero.id), 30, LocalDate.now());
    check(
        known.rows.size() == 2
            && known.missing == 1
            && known.mean.equals("12,38")
            && known.median.equals("12,375"),
        "comparable totals");
    Journal.Series unknown = new Journal.Series(all, all.find(solo.id), 0, LocalDate.now());
    check(unknown.rows.size() == 1 && unknown.mean == null, "unknown maximum");
    Random random = new Random(7258);
    s = new Scores();
    int[] cents = new int[CELLS];
    Arrays.fill(cents, -1);
    for (int i = 0; i < 2000; i++) {
      int k = random.nextInt(CELLS);
      cents[k] = i % 8 == 0 ? -1 : i % 11 == 0 ? 0 : random.nextInt(1001);
      s.boxes[k] =
          cents[k] < 0
              ? null
              : BigDecimal.valueOf(cents[k], 2).stripTrailingZeros().toPlainString();
      int sum = 0, entered = 0;
      for (int n : cents)
        if (n >= 0) {
          sum += n;
          entered++;
        }
      Ledger l = Ledger.preview(t, s);
      check(
          l.page.filled == entered
              && Objects.equals(
                  l.page.amount,
                  entered == 0
                      ? null
                      : BigDecimal.valueOf(sum, 2).stripTrailingZeros().toPlainString()),
          "decimal arithmetic");
      check(l.complete() == (entered == CELLS), "completion");
    }
    System.out.println("PASS " + count + " checks");
  }
}
