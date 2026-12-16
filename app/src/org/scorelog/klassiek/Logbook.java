package org.scorelog.klassiek;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.Objects;
import java.util.UUID;

final class Logbook {
  static final int CELLS = 25;

  enum Variant {
    ISSF("ISSF · 50 m geweer"),
    BR50("BR50 · België");
    private final String label;

    Variant(String label) {
      this.label = label;
    }

    String title() {
      return label;
    }
  }

  static final class Turn {
    final String id, day;
    final Variant variant;
    final long firstSaved, saved;
    final Scores scores;

    Turn(Variant type) {
      this(UUID.randomUUID().toString(), LocalDate.now().toString(), type, 0, 0, new Scores());
    }

    Turn(String id, String day, Variant variant, long original, long revision, Scores values) {
      this.id = UUID.fromString(id).toString();
      this.day = LocalDate.parse(day).toString();
      this.variant = variant;
      this.firstSaved = original;
      this.saved = revision;
      this.scores = values.copy();
      if (variant != Variant.BR50 && scores.filled() > 0)
        throw new IllegalArgumentException("Geen vakken");
    }

    Turn update(Scores values, long now) {
      return new Turn(
          id, day, variant, firstSaved > 0 ? firstSaved : now, Math.max(now, saved + 1), values);
    }
  }

  /**
   * A manual result and an independent transcription of optional boxes. Numbers stay decimal. A
   * missing value is never treated as a scored zero.
   */
  static final class Scores {
    String total, maximum;
    final String[] boxes = new String[CELLS];

    static String parse(String raw) {
      if (raw == null || raw.trim().isEmpty()) return null;
      String s = raw.trim().replace(',', '.');
      if (!s.matches("[0-9]{1,7}(?:[.][0-9]{1,2})?"))
        throw new IllegalArgumentException("Ongeldig getal");
      return new BigDecimal(s).stripTrailingZeros().toPlainString();
    }

    static String local(String n) {
      return n == null ? "" : n.replace('.', ',');
    }

    int filled() {
      int n = 0;
      for (String v : boxes) if (v != null) n++;
      return n;
    }

    boolean same(Scores other) {
      return Objects.equals(total, other.total)
          && Objects.equals(maximum, other.maximum)
          && Arrays.equals(boxes, other.boxes);
    }

    String sum() {
      BigDecimal sum = null;
      for (String v : boxes)
        if (v != null) {
          BigDecimal n = new BigDecimal(v);
          sum = sum == null ? n : sum.add(n);
        }
      return sum == null ? null : sum.stripTrailingZeros().toPlainString();
    }

    Scores copy() {
      Scores next = new Scores();
      next.total = total;
      next.maximum = maximum;
      System.arraycopy(boxes, 0, next.boxes, 0, CELLS);
      return next;
    }
  }

  private Logbook() {}
}
