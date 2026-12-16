package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.util.*;

/** Read-only projection of committed totals. Only complete totals are compared. */
final class Journal {
  static final class Item {
    final Turn turn;
    final String id, family, key, kind;
    final Variant variant;
    final LocalDate day;
    final long first;
    final Ledger result;
    final BigDecimal value;

    Item(Turn t) {
      turn = t;
      result = Ledger.stored(t);
      id = t.id;
      variant = t.variant;
      day = LocalDate.parse(t.day);
      first = t.firstSaved;
      value = result.total == null ? null : new BigDecimal(result.total);
      family = variant.name();
      kind = t.hasGeometry() ? "2D-diagram" : "Handmatig";
      // Keep an unknown denominator isolated, even if the resulting values happen to match.
      key =
          family
              + "|"
              + (value == null
                  ? "open"
                  : result.source.name()
                      + "|"
                      + (result.maximum == null ? "solo:" + id : result.maximum));
    }

    String heading() {
      return variant.title() + " · " + kind;
    }

    String seriesLabel() {
      return value == null
          ? "Zonder eindscore"
          : result.source.label
              + " · "
              + (result.maximum == null
                  ? "maximum onbekend"
                  : "max. " + Scores.local(result.maximum));
    }
  }

  static final class Group {
    final Item lead;
    int size = 1;

    Group(Item item) {
      lead = item;
    }
  }

  final ArrayList<Item> items = new ArrayList<>();
  final LinkedHashMap<String, Group> groups = new LinkedHashMap<>();

  Journal(List<Turn> records) {
    for (Turn t : records) if (t.saved > 0) items.add(new Item(t));
    items.sort(
        Comparator.comparing((Item r) -> r.day)
            .thenComparingLong(r -> r.first)
            .thenComparing(r -> r.id));
    for (int i = items.size() - 1; i >= 0; i--) {
      Item row = items.get(i);
      Group existing = groups.get(row.key);
      if (existing == null) groups.put(row.key, new Group(row));
      else existing.size++;
    }
  }

  Item find(String id) {
    if (id == null && !items.isEmpty()) return items.get(items.size() - 1);
    for (Item item : items) if (item.id.equals(id)) return item;
    return null;
  }

  static String decimal(BigDecimal value) {
    return Scores.local(value.stripTrailingZeros().toPlainString());
  }

  static final class Series {
    final Item anchor;
    final ArrayList<Item> rows = new ArrayList<>();
    final ArrayList<Item> open = new ArrayList<>();
    final LocalDate start, end;
    int missing, partial;
    String mean, median, low, high;

    Series(Journal journal, Item item, int days, LocalDate today) {
      anchor = item;
      if (days < 0) throw new IllegalArgumentException("Ongeldig datumbereik");
      start = days == 0 ? null : today.minusDays(days - 1);
      end = days == 0 ? null : today;
      if (item == null) return;
      List<BigDecimal> totals = new ArrayList<>();
      for (Item row : journal.items) {
        if (start != null && (row.day.isBefore(start) || row.day.isAfter(end))) continue;
        if (!item.family.equals(row.family)) continue;
        if (row.value == null) {
          open.add(row);
          if (row.result.source == Ledger.Source.PARTIAL) partial++;
          else missing++;
        }
        if (!item.key.equals(row.key)) continue;
        rows.add(row);
        if (row.value != null) totals.add(row.value);
      }
      int n = totals.size();
      if (n < 2) return;
      if (item.result.maximum == null) throw new IllegalStateException("Onbekend maximum");
      Collections.sort(totals);
      BigDecimal sum = BigDecimal.ZERO;
      for (BigDecimal value : totals) sum = sum.add(value);
      mean = decimal(sum.divide(BigDecimal.valueOf(n), 2, RoundingMode.HALF_UP));
      median =
          decimal(totals.get((n - 1) / 2).add(totals.get(n / 2)).divide(BigDecimal.valueOf(2)));
      low = decimal(totals.get(0));
      high = decimal(totals.get(n - 1));
    }
  }
}
