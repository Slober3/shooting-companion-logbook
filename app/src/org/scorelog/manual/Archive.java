package org.scorelog.manual;

import static org.scorelog.manual.Logbook.*;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import java.util.*;
import org.json.*;

/** A single SQLite row atomically replaces all manual and 2D geometry values of one session. */
final class Archive extends SQLiteOpenHelper {
  Archive(Context context) {
    super(context.getApplicationContext(), "scorelog.db", null, 2);
  }

  @Override
  public void onCreate(SQLiteDatabase db) {
    db.execSQL(
        "CREATE TABLE sessions (id TEXT PRIMARY KEY NOT NULL, day TEXT NOT NULL,"
            + " variant TEXT NOT NULL, created INTEGER NOT NULL, revision INTEGER NOT NULL,"
            + " total TEXT, maximum TEXT, fields TEXT NOT NULL, geometry TEXT)");
  }

  @Override
  public void onUpgrade(SQLiteDatabase db, int before, int after) {
    if (before == 1 && after == 2) {
      db.execSQL("ALTER TABLE sessions ADD COLUMN geometry TEXT");
      return;
    }
    throw new IllegalStateException("Onbekende opslagversie");
  }

  static final class Records {
    final List<Turn> items = new ArrayList<>();
    int unreadable;
  }

  private static TargetGeometry.GeometryData parseGeometry(String raw) throws JSONException {
    if (raw == null || raw.trim().isEmpty()) return null;
    JSONObject obj = new JSONObject(raw);
    TargetGeometry.Profile profile = TargetGeometry.Profile.valueOf(obj.getString("profile"));
    TargetGeometry.EdgeMode mode = TargetGeometry.EdgeMode.valueOf(obj.getString("edgeMode"));
    java.math.BigDecimal diameter = TargetGeometry.parseDiameterMm(obj.getString("diameter"));
    JSONArray arr = obj.getJSONArray("points");
    List<TargetGeometry.DataPoint> pts = new ArrayList<>(arr.length());
    for (int i = 0; i < arr.length(); i++) {
      JSONObject item = arr.getJSONObject(i);
      pts.add(
          new TargetGeometry.DataPoint(
              item.getString("id"),
              item.getInt("bull"),
              TargetGeometry.parseSignedMm(item.getString("x")),
              TargetGeometry.parseSignedMm(item.getString("y")),
              item.optBoolean("miss", false)));
    }
    return new TargetGeometry.GeometryData(profile, mode, diameter, pts);
  }

  private static String serializeGeometry(TargetGeometry.GeometryData g) {
    if (g == null) return null;
    try {
      JSONObject obj = new JSONObject();
      obj.put("profile", g.profile.name());
      obj.put("edgeMode", g.edgeMode.name());
      obj.put("diameter", g.pointDiameterMm.toPlainString());
      JSONArray arr = new JSONArray();
      for (TargetGeometry.DataPoint p : g.points) {
        JSONObject item = new JSONObject();
        item.put("id", p.id);
        item.put("bull", p.bullIndex);
        item.put("x", p.xMm.toPlainString());
        item.put("y", p.yMm.toPlainString());
        if (p.miss) item.put("miss", true);
        arr.put(item);
      }
      obj.put("points", arr);
      return obj.toString();
    } catch (JSONException unexpected) {
      throw new IllegalStateException(unexpected);
    }
  }

  private static Turn parse(Cursor c) throws JSONException {
    Scores s = new Scores();
    s.total = Scores.parse(c.getString(5));
    s.maximum = Scores.parse(c.getString(6));
    JSONArray entries = new JSONArray(c.getString(7));
    if (entries.length() != CELLS) throw new JSONException("Onjuist aantal velden");
    for (int i = 0; i < CELLS; i++)
      if (!entries.isNull(i)) s.boxes[i] = Scores.parse(entries.getString(i));
    if (!c.isNull(8)) s.geometry = parseGeometry(c.getString(8));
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
                "SELECT id, day, variant, created, revision, total, maximum, fields, geometry"
                    + " FROM sessions ORDER BY revision DESC, id",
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
    String geom = serializeGeometry(t.scores.geometry);
    if (geom == null) row.putNull("geometry");
    else row.put("geometry", geom);
    SQLiteDatabase db = getWritableDatabase();
    if (original.saved == 0) db.insertOrThrow("sessions", null, row);
    else if (db.update("sessions", row, "id=? AND revision=?", keys(original)) != 1)
      throw new IllegalStateException("Sessie gewijzigd");
    return t;
  }

  void remove(Turn t) {
    if (getWritableDatabase().delete("sessions", "id=? AND revision=?", keys(t)) != 1)
      throw new IllegalStateException("Sessie gewijzigd");
  }

  private static String[] keys(Turn t) {
    return new String[] {t.id, String.valueOf(t.saved)};
  }
}
