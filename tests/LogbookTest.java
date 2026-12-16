package org.scorelog.klassiek;

import static org.scorelog.klassiek.Logbook.*;

import java.util.Arrays;
import java.util.Objects;

public final class LogbookTest {
  static void expect(Object expected, Object result) {
    if (!Objects.equals(expected, result)) throw new AssertionError(expected + " != " + result);
  }

  public static void main(String[] args) {
    Turn entry = new Turn(Variant.BR50);
    Scores input = new Scores();
    expect(null, input.sum());
    expect(Ledger.Source.EMPTY, Ledger.preview(entry, input).source);
    input.boxes[0] = Scores.parse("0");
    input.boxes[1] = Scores.parse(" ");
    input.boxes[2] = Scores.parse("9");
    expect(2, input.filled());
    expect("9", input.sum());
    input.boxes[2] = Scores.parse("8");
    Turn saved = entry.update(input, 1);
    Ledger part = Ledger.stored(saved);
    expect(Ledger.Source.PARTIAL, part.source);
    expect(null, part.total);
    expect("8", part.subtotal());
    expect(2, part.page.filled);
    expect("0", saved.scores.boxes[0]);
    expect(null, saved.scores.boxes[1]);
    Arrays.fill(input.boxes, Scores.parse("8"));
    Turn complete = saved.update(input, 2);
    expect(saved.id, complete.id);
    expect(2, saved.scores.filled());
    expect("200", Ledger.stored(complete).total);
    expect(Ledger.Source.CARD, Ledger.stored(complete).source);
    input.total = Scores.parse("198,50");
    expect("198,5", Ledger.preview(complete, input).amount());
    expect("200", Ledger.preview(complete, input).subtotal());
    input.total = Scores.parse("0");
    expect("0", Ledger.preview(complete, input).amount());
    input.total = null;
    expect("200", Ledger.preview(complete, input).amount());
    Scores issf = new Scores();
    issf.total = Scores.parse("42,5");
    issf.maximum = Scores.parse("50");
    Ledger single = Ledger.stored(new Turn(Variant.ISSF).update(issf, 3));
    expect("42,5", single.amount());
    expect("50", single.maximum);
    expect(Ledger.Source.MANUAL, single.source);
    System.out.println("OK · BR50 leeg, nul, vervanging, deelscore, 25 vakken, eindscore en ISSF");
  }
}
