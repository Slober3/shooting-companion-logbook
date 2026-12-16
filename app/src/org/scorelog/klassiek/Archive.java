package org.scorelog.klassiek;

import static org.scorelog.klassiek.Logbook.*;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import java.util.*;
import org.json.*;

/** A single SQLite row atomically replaces all manual values belonging to one session. */
final class Archive extends SQLiteOpenHelper {
  Archive(Context context) {
    super(context.getApplicationContext(), "scorelog.db", null, 1);
  }

  @Override
  public void onCreate(SQLiteDatabase db) {
    db.execSQL(
        "CREATE TABLE sessions (id TEXT PRIMARY KEY NOT NULL, day TEXT NOT NULL,"
            + " variant TEXT NOT NULL, created INTEGER NOT NULL, revision INTEGER NOT NULL,"
            + " total TEXT, maximum TEXT, fields TEXT NOT NULL)");
  }

  @Override
  public void onUpgrade(SQLiteDatabase db, int before, int after) {
    throw new IllegalStateException("Onbekende opslagversie");
  }

  static final class Records {
    final List<Turn> items = new ArrayList<>();
    int unreadable;
  }

  private static Turn parse(Cursor c) throws JSONException {
    Scores s = new Scores();
    s.total = Scores.parse(c.getString(5));
    s.maximum = Scores.parse(c.getString(6));
    JSONArray entries = new JSONArray(c.getString(7));
    if (entries.length() != CELLS) throw new JSONException("Onjuist aantal velden");
    for (int i = 0; i < CELLS; i++)
      if (!entries.isNull(i)) s.boxes[i] = Scores.parse(entries.getString(i));
    Turn t =
        new Turn(
            c.getString(0),
            c.getString(1),
            Variant.valueOf(c.getString(2)),
            c.getLong(3),
            c.getLong(4),
            s);
    Ledger.stored(t);
    return t;
  }

  Records read() {
    Records result = new Records();
    try (Cursor cursor =
        getReadableDatabase()
            .rawQuery(
                "SELECT id, day, variant, created, revision, total, maximum, fields FROM sessions"
                    + " ORDER BY revision DESC, id",
                null)) {
      while (cursor.moveToNext()) {
        try {
          result.items.add(parse(cursor));
        } catch (JSONException | IllegalArgumentException | java.time.DateTimeException ex) {
          result.unreadable++;
        }
      }
    }
    return result;
  }

  Turn save(Turn original, Scores values) {
    Turn t = original.update(values, System.currentTimeMillis());
    Ledger.stored(t);
    SQLiteDatabase db = getWritableDatabase();
    ContentValues row = row(t);
    if (original.saved == 0) db.insertOrThrow("sessions", null, row);
    else if (db.update("sessions", row, "id=? AND revision=?", keys(original)) != 1)
      throw new IllegalStateException("Sessie gewijzigd");
    return t;
  }

  private ContentValues row(Turn t) {
    ContentValues row = new ContentValues();
    row.put("id", t.id);
    row.put("day", t.day);
    row.put("created", t.firstSaved);
    row.put("revision", t.saved);
    row.put("variant", t.variant.name());
    row.put("total", t.scores.total);
    row.put("maximum", t.scores.maximum);
    JSONArray fields = new JSONArray();
    for (String v : t.scores.boxes) fields.put(v == null ? JSONObject.NULL : v);
    row.put("fields", fields.toString());
    return row;
  }

  // A stale selection cannot partially remove a batch or overwrite a newer row on undo.
  void changeSelection(List<Turn> selected, boolean restore) {
    SQLiteDatabase db = getWritableDatabase();
    db.beginTransaction();
    try {
      for (Turn t : selected) {
        if (restore) db.insertOrThrow("sessions", null, row(t));
        else if (db.delete("sessions", "id=? AND revision=?", keys(t)) != 1)
          throw new IllegalStateException("Sessie gewijzigd");
      }
      db.setTransactionSuccessful();
    } finally {
      db.endTransaction();
    }
  }

  private static String[] keys(Turn t) {
    return new String[] {t.id, String.valueOf(t.saved)};
  }
}
