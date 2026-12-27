import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';
import 'package:app/data/services/database/migrations/text_constraints.dart';

class Migration0002IndicatorPanels extends DatabaseMigration {
  const Migration0002IndicatorPanels()
    : super(2, _apply, name: '0002_indicator_panels');

  static const _periods = "('day', 'week', 'month', 'quarter', 'year')";

  static void _apply(Database db) {
    db.execute('''CREATE TABLE indicator_panels (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL CHECK (${boundedTextCheck('name', 60)}),
      period TEXT NOT NULL CHECK (period IN $_periods),
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0),
      revision INTEGER NOT NULL CHECK (typeof(revision) = 'integer' AND revision >= 0),
      created_at_utc TEXT NOT NULL
    )''');
    // Source ids survive removal of the activity they point to.
    db.execute('''CREATE TABLE indicators (
      id TEXT PRIMARY KEY NOT NULL,
      panel_id TEXT NOT NULL REFERENCES indicator_panels(id) ON DELETE CASCADE,
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0),
      measure TEXT NOT NULL CHECK (measure IN (
        'completedTasks', 'completionRate', 'trackedTime', 'sessions',
        'activeDays', 'field', 'goalsReached', 'goal'
      )),
      source_kind TEXT NOT NULL CHECK (source_kind IN ('everything', 'type', 'task', 'goal')),
      source_id TEXT,
      field_type_id TEXT,
      field_id TEXT,
      view TEXT NOT NULL CHECK (view IN ('number', 'overTime', 'ranking', 'progress', 'list')),
      period TEXT CHECK (period IS NULL OR period IN $_periods),
      wide INTEGER NOT NULL CHECK (wide IN (0, 1)),
      name TEXT CHECK (name IS NULL OR (${boundedTextCheck('name', 60)})),
      UNIQUE (panel_id, position),
      CHECK ((source_kind = 'everything') = (source_id IS NULL)),
      CHECK ((measure = 'field') = (field_type_id IS NOT NULL)),
      CHECK ((measure = 'field') = (field_id IS NOT NULL)),
      CHECK ((measure = 'goal') = (source_kind = 'goal'))
    )''');
  }
}
