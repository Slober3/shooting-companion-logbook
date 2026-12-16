package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;

import java.math.BigDecimal;

/** Only manually entered decimal values can contribute to the result. */
final class Ledger {
  enum Source {
    MANUAL("Ingevulde eindscore"),
    CARD("Som van vakken"),
    PARTIAL("Deelscore"),
    EMPTY("Nog niet gescoord");
    final String label;

    Source(String text) {
      label = text;
    }
  }

  static final class Page {
    final String amount;
    final int filled;

    Page(Scores values) {
      amount = values.sum();
      filled = values.filled();
    }
  }

  final boolean boxes;
  final boolean hasGeometry;
  final Page page;
  final String maximum, total;
  final Source source;

  private Ledger(Variant variant, Scores input) {
    boxes = variant == Variant.BR50;
    hasGeometry = input.geometry != null && input.geometry.hasPoints();
    page = new Page(input);
    if (!boxes && page.filled > 0) throw new IllegalArgumentException("Geen vakken");
    if (input.total != null) {
      total = input.total;
      source = Source.MANUAL;
    } else if (page.filled == CELLS) {
      total = page.amount;
      source = Source.CARD;
    } else {
      total = null;
      source = page.filled == 0 ? Source.EMPTY : Source.PARTIAL;
    }
    maximum = input.maximum;
    if (maximum != null
        && (new BigDecimal(maximum).signum() <= 0
            || (total != null && new BigDecimal(total).compareTo(new BigDecimal(maximum)) > 0)))
      throw new IllegalArgumentException("Maximum");
  }

  static Ledger stored(Turn t) {
    if (t.saved <= 0) throw new IllegalArgumentException("Geen opgeslagen sessie");
    return new Ledger(t.variant, t.scores);
  }

  static Ledger preview(Turn target, Scores proposed) {
    return new Ledger(target.variant, proposed);
  }

  boolean complete() {
    return total != null;
  }

  String sourceTitle() {
    if (hasGeometry) {
      if (complete()) return "2D-diagram · berekende eindscore";
      if (source == Source.PARTIAL) return "2D-diagram · deelscore";
    }
    return source.label;
  }

  String count() {
    return page.filled + "/" + CELLS + " vakken";
  }

  String amount() {
    return Scores.local(total);
  }

  String subtotal() {
    return Scores.local(page.amount);
  }

  String shortLabel() {
    return sourceTitle()
        + (complete() ? " " + amount() : source == Source.PARTIAL ? " " + subtotal() : "");
  }
}
