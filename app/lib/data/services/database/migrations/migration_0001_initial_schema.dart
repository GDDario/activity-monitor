import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/database_migration.dart';
import 'package:app/data/services/database/migrations/text_constraints.dart';
import 'package:app/data/services/tracking_codec.dart';
import 'package:app/domain/models/task_tracking.dart';

/// The whole schema, without sample records.
///
/// It replaces the five earlier migrations under a name of its own, so a
/// database that only has the first of them, `0001_baseline`, is not taken for
/// a current one.
class Migration0001InitialSchema extends DatabaseMigration {
  const Migration0001InitialSchema()
    : super(1, _apply, name: '0001_initial_schema');

  static void _apply(Database db) {
    _createPeopleTables(db);
    _createTaskTables(db);
    _createProfileTable(db);
    _createNotificationTables(db);
    _createTrackingTables(db);
    _createFocusTable(db);
    _createGoalTables(db);
    _createIndicatorTables(db);
  }

  static String _date(String name) =>
      "instr($name, char(0)) = 0 AND length($name) = 10 AND $name GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' "
      "AND substr($name, 6, 2) BETWEEN '01' AND '12' AND substr($name, 9, 2) BETWEEN '01' AND '31'";

  static const _window = '''
    CHECK ((start_minute IS NULL AND end_minute IS NULL) OR
      (start_minute IS NOT NULL AND end_minute IS NOT NULL AND
       typeof(start_minute) = 'integer' AND typeof(end_minute) = 'integer' AND
       start_minute >= 0 AND start_minute < end_minute AND end_minute < 1440)),
    CHECK (reminder_minutes_before IS NULL OR
      (start_minute IS NOT NULL AND end_minute IS NOT NULL AND
       reminder_minutes_before IN (0, 5, 15, 30, 60)))
  ''';
  static const _cadence = "cadence IN ('one-time', 'daily', 'weekly')";

  static void _createPeopleTables(Database db) {
    db.execute('''CREATE TABLE calendar_participants (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL CHECK(length(trim(name)) > 0),
      role TEXT CHECK(role IS NULL OR (length(trim(role)) <= 100)),
      revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0)
    )''');
    db.execute('''CREATE TABLE person_categories (
      participant_id TEXT NOT NULL REFERENCES calendar_participants(id) ON DELETE CASCADE,
      category TEXT NOT NULL CHECK(category IN ('work','household','creative','family')),
      PRIMARY KEY(participant_id,category)
    )''');
  }

  static void _createTaskTables(Database db) {
    db.execute('''CREATE TABLE tasks (
      id TEXT PRIMARY KEY NOT NULL,
      title TEXT NOT NULL CHECK (${boundedTextCheck('title', 200)}),
      notes TEXT CHECK (notes IS NULL OR (${boundedTextCheck('notes', 10000, blank: true)})),
      priority TEXT NOT NULL DEFAULT 'low' CHECK (priority IN ('low', 'medium', 'high')),
      cadence TEXT NOT NULL DEFAULT 'one-time' CHECK ($_cadence),
      recurrence_enabled INTEGER NOT NULL DEFAULT 0 CHECK (recurrence_enabled IN (0, 1)),
      start_date TEXT NOT NULL CHECK (${_date('start_date')}),
      rule_effective_date TEXT CHECK (rule_effective_date IS NULL OR (${_date('rule_effective_date')})),
      start_minute INTEGER, end_minute INTEGER, reminder_minutes_before INTEGER,
      streak_enabled INTEGER NOT NULL DEFAULT 0 CHECK (streak_enabled IN (0, 1)),
      day_period TEXT CHECK (day_period IS NULL OR day_period IN ('morning', 'afternoon', 'evening')),
      revision INTEGER NOT NULL DEFAULT 0 CHECK (typeof(revision) = 'integer' AND revision >= 0),
      created_at_utc TEXT, updated_at_utc TEXT,
      tracking_setup TEXT NOT NULL DEFAULT '{}' CHECK(json_valid(tracking_setup)),
      CHECK (cadence <> 'one-time' OR recurrence_enabled = 0),
      CHECK (streak_enabled = 0 OR (cadence = 'daily' AND recurrence_enabled = 1)),
      CHECK (day_period IS NULL OR cadence = 'daily'),
      $_window
    )''');
    db.execute('''CREATE TABLE task_weekdays (
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      weekday INTEGER NOT NULL CHECK (typeof(weekday) = 'integer' AND weekday BETWEEN 1 AND 7),
      PRIMARY KEY (task_id, weekday)
    )''');
    db.execute('''CREATE TABLE task_occurrences (
      id TEXT PRIMARY KEY NOT NULL,
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      scheduled_date TEXT NOT NULL CHECK (${_date('scheduled_date')}),
      effective_date TEXT NOT NULL CHECK (${_date('effective_date')}),
      start_minute INTEGER, end_minute INTEGER, reminder_minutes_before INTEGER,
      completed INTEGER NOT NULL DEFAULT 0 CHECK (completed IN (0, 1)),
      completed_at_utc TEXT, deleted_at_utc TEXT,
      is_schedule_exception INTEGER NOT NULL DEFAULT 0 CHECK (is_schedule_exception IN (0, 1)),
      revision INTEGER NOT NULL DEFAULT 0 CHECK (typeof(revision) = 'integer' AND revision >= 0),
      UNIQUE (task_id, scheduled_date), UNIQUE (task_id, id),
      CHECK (completed = 1 OR completed_at_utc IS NULL),
      $_window
    )''');
    db.execute('''CREATE TABLE task_subtasks (
      id TEXT PRIMARY KEY NOT NULL,
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      title TEXT NOT NULL CHECK (${boundedTextCheck('title', 200)}),
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0),
      active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
      UNIQUE (task_id, id)
    )''');
    db.execute('''CREATE TABLE task_occurrence_subtasks (
      task_id TEXT NOT NULL,
      occurrence_id TEXT NOT NULL, subtask_id TEXT NOT NULL,
      completed INTEGER NOT NULL DEFAULT 0 CHECK (completed IN (0, 1)),
      PRIMARY KEY (occurrence_id, subtask_id),
      FOREIGN KEY (task_id, occurrence_id) REFERENCES task_occurrences(task_id, id) ON DELETE CASCADE,
      FOREIGN KEY (task_id, subtask_id) REFERENCES task_subtasks(task_id, id) ON DELETE CASCADE
    )''');
    db.execute('''CREATE TABLE tags (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL CHECK (${boundedTextCheck('name', 32)}),
      normalized_name TEXT NOT NULL UNIQUE CHECK (${boundedTextCheck('normalized_name', 32)} AND normalized_name = trim(normalized_name, $sqlWhitespace))
    )''');
    db.execute('''CREATE TABLE task_tags (
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
      PRIMARY KEY (task_id, tag_id)
    )''');
    db.execute('''CREATE TABLE task_participants (
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      participant_id TEXT NOT NULL REFERENCES calendar_participants(id) ON DELETE CASCADE,
      PRIMARY KEY (task_id, participant_id)
    )''');
    db.execute('''CREATE TABLE task_schedule_history (
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      effective_from TEXT NOT NULL CHECK (${_date('effective_from')}),
      effective_until TEXT NOT NULL CHECK (${_date('effective_until')}),
      start_date TEXT NOT NULL CHECK (${_date('start_date')}),
      cadence TEXT NOT NULL CHECK ($_cadence),
      recurrence_enabled INTEGER NOT NULL CHECK (recurrence_enabled IN (0, 1)),
      weekday_mask INTEGER NOT NULL CHECK (typeof(weekday_mask) = 'integer' AND weekday_mask BETWEEN 0 AND 127),
      start_minute INTEGER, end_minute INTEGER, reminder_minutes_before INTEGER,
      PRIMARY KEY (task_id, effective_from),
      CHECK (effective_until > effective_from),
      CHECK (cadence <> 'one-time' OR recurrence_enabled = 0),
      CHECK ((cadence = 'weekly' AND recurrence_enabled = 1 AND weekday_mask > 0) OR
             ((cadence <> 'weekly' OR recurrence_enabled = 0) AND weekday_mask = 0)),
      $_window
    )''');
    db.execute(
      'CREATE UNIQUE INDEX task_subtasks_active_position ON task_subtasks(task_id, position) WHERE active = 1',
    );
    db.execute(
      'CREATE INDEX task_occurrences_visible ON task_occurrences(effective_date, completed, id) WHERE deleted_at_utc IS NULL',
    );
    db.execute(
      'CREATE INDEX task_participants_participant ON task_participants(participant_id, task_id)',
    );
    db.execute('CREATE INDEX task_tags_tag ON task_tags(tag_id, task_id)');
    db.execute(
      'CREATE INDEX task_occurrence_subtasks_subtask ON task_occurrence_subtasks(task_id, subtask_id)',
    );
  }

  static void _createProfileTable(Database db) {
    db.execute('''CREATE TABLE local_profile (
      slot INTEGER PRIMARY KEY CHECK(slot=1),
      id TEXT NOT NULL UNIQUE CHECK(length(trim(id))>0),
      display_name TEXT NOT NULL CHECK(display_name=trim(display_name) AND length(display_name) BETWEEN 1 AND 100),
      appearance TEXT NOT NULL CHECK(appearance IN ('system','light','dark')),
      language TEXT NOT NULL CHECK(language IN ('device','enUs','ptBr')),
      avatar_png BLOB CHECK(avatar_png IS NULL OR (typeof(avatar_png)='blob' AND length(avatar_png) BETWEEN 1 AND 5242880)),
      revision INTEGER NOT NULL CHECK(revision>=0)
    )''');
  }

  static void _createNotificationTables(Database db) {
    db.execute(
      'CREATE TABLE notification_settings(slot INTEGER PRIMARY KEY CHECK(slot=1),enabled INTEGER NOT NULL CHECK(enabled IN(0,1)))',
    );
    db.execute('INSERT INTO notification_settings VALUES(1,0)');
    db.execute(
      'CREATE TABLE notification_ids(id INTEGER PRIMARY KEY AUTOINCREMENT CHECK(id BETWEEN 1 AND 2147483647),occurrence_id TEXT NOT NULL UNIQUE CHECK(length(trim(occurrence_id)) BETWEEN 1 AND 100))',
    );
  }

  static void _createTrackingTables(Database db) {
    db.execute('''CREATE TABLE task_types (
      id TEXT PRIMARY KEY NOT NULL,
      normalized_name TEXT NOT NULL UNIQUE CHECK(length(normalized_name) BETWEEN 1 AND 64),
      builtin INTEGER NOT NULL CHECK(builtin IN (0,1)),
      revision INTEGER NOT NULL DEFAULT 0 CHECK(revision>=0),
      hidden INTEGER NOT NULL DEFAULT 0 CHECK(hidden IN (0,1)),
      notice INTEGER NOT NULL DEFAULT 0 CHECK(notice IN (0,1)),
      definition TEXT NOT NULL CHECK(json_valid(definition))
    )''');
    installBuiltinTaskTypes(db, builtinTaskTypes(), initial: true);
    db.execute('''CREATE TABLE task_activity_logs (
      id TEXT PRIMARY KEY NOT NULL,
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      occurrence_id TEXT REFERENCES task_occurrences(id) ON DELETE SET NULL,
      recorded_at TEXT NOT NULL,
      revision INTEGER NOT NULL CHECK(revision>=0),
      payload TEXT NOT NULL CHECK(json_valid(payload))
    )''');
    db.execute(
      'CREATE INDEX task_activity_logs_by_task ON task_activity_logs(task_id,recorded_at,id)',
    );
    // recorded_at is the instant the session started.
    db.execute(
      'CREATE INDEX task_activity_logs_by_start ON task_activity_logs(recorded_at, id)',
    );
    db.execute('''CREATE TABLE task_activity_segments (
      log_id TEXT NOT NULL REFERENCES task_activity_logs(id) ON DELETE CASCADE,
      position INTEGER NOT NULL CHECK (position >= 0),
      started_at_utc TEXT NOT NULL,
      ended_at_utc TEXT NOT NULL CHECK (ended_at_utc > started_at_utc),
      PRIMARY KEY (log_id, position)
    )''');
    db.execute(
      'CREATE INDEX task_activity_segments_by_start ON task_activity_segments(started_at_utc)',
    );
  }

  static void _createFocusTable(Database db) {
    // log_id has no reference: the log is only created once time is recorded.
    db.execute('''CREATE TABLE focus_session (
      singleton INTEGER PRIMARY KEY CHECK(singleton=1),
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      occurrence_id TEXT REFERENCES task_occurrences(id) ON DELETE CASCADE,
      log_id TEXT NOT NULL,
      phase TEXT NOT NULL CHECK(phase IN ('focus','shortBreak','longBreak')),
      interval_number INTEGER NOT NULL CHECK(interval_number BETWEEN 1 AND 4),
      remaining_ms INTEGER NOT NULL CHECK(remaining_ms>=0),
      ends_at_ms INTEGER,
      running_since_ms INTEGER,
      revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0)
    )''');
  }

  static void _createGoalTables(Database db) {
    db.execute('''CREATE TABLE goals (
      id TEXT PRIMARY KEY NOT NULL,
      title TEXT NOT NULL CHECK (${boundedTextCheck('title', 200)}),
      description TEXT CHECK (description IS NULL OR (${boundedTextCheck('description', 10000, blank: true)})),
      measure TEXT NOT NULL CHECK (measure IN ('time', 'sessions', 'activeDays', 'occurrences', 'metric', 'completionRate', 'level', 'finishedTasks')),
      unit TEXT CHECK (unit IS NULL OR (${boundedTextCheck('unit', 32, blank: true)})),
      cadence TEXT NOT NULL CHECK (cadence IN ('week', 'month', 'quarter', 'year', 'fixed')),
      start_date TEXT NOT NULL CHECK (${_date('start_date')}),
      end_date TEXT CHECK (end_date IS NULL OR (${_date('end_date')})),
      state TEXT NOT NULL CHECK (state IN ('active', 'paused', 'archived')),
      archived_on TEXT CHECK (archived_on IS NULL OR (${_date('archived_on')})),
      revision INTEGER NOT NULL DEFAULT 0 CHECK (typeof(revision) = 'integer' AND revision >= 0),
      created_at_utc TEXT NOT NULL,
      direction TEXT NOT NULL DEFAULT 'atLeast' CHECK (direction IN ('atLeast', 'atMost')),
      reading TEXT CHECK (reading IN ('latest', 'best')),
      source_type_id TEXT,
      source_field_id TEXT,
      CHECK ((measure IN ('metric', 'level')) = (unit IS NOT NULL)),
      CHECK ((measure = 'level') = (reading IS NOT NULL)),
      CHECK (measure NOT IN ('completionRate', 'finishedTasks') OR direction = 'atLeast'),
      CHECK (source_type_id IS NULL OR (length(trim(source_type_id, $sqlWhitespace)) > 0 AND measure != 'level')),
      CHECK ((source_type_id IS NOT NULL AND measure = 'metric') = (source_field_id IS NOT NULL)),
      CHECK (source_field_id IS NULL OR length(trim(source_field_id, $sqlWhitespace)) > 0),
      CHECK (end_date IS NULL OR (cadence = 'fixed' AND end_date > start_date))
    )''');
    // Whether a metric is required depends on the goal's measure, which only
    // the domain model can check.
    db.execute('''CREATE TABLE goal_tasks (
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      metric_id TEXT CHECK (metric_id IS NULL OR length(trim(metric_id, $sqlWhitespace)) > 0),
      PRIMARY KEY (goal_id, task_id)
    )''');
    db.execute(
      'CREATE INDEX goal_tasks_by_task ON goal_tasks(task_id, goal_id)',
    );
    // Time targets are stored in seconds.
    db.execute('''CREATE TABLE goal_targets (
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      effective_from TEXT NOT NULL CHECK (${_date('effective_from')}),
      target REAL NOT NULL CHECK (typeof(target) = 'real' AND target > 0 AND target < 9e999),
      PRIMARY KEY (goal_id, effective_from)
    )''');
    db.execute('''CREATE TABLE goal_breaks (
      id TEXT PRIMARY KEY NOT NULL,
      goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      kind TEXT NOT NULL CHECK (kind IN ('break', 'pause')),
      from_date TEXT NOT NULL CHECK (${_date('from_date')}),
      until_date TEXT CHECK (until_date IS NULL OR (${_date('until_date')})),
      CHECK (until_date IS NULL OR until_date >= from_date),
      CHECK (kind = 'pause' OR until_date IS NOT NULL)
    )''');
    db.execute(
      "CREATE UNIQUE INDEX goal_breaks_open_pause ON goal_breaks(goal_id) WHERE kind = 'pause' AND until_date IS NULL",
    );
  }

  static const _periods = "('day', 'week', 'month', 'quarter', 'year')";

  static void _createIndicatorTables(Database db) {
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
        'activeDays', 'field', 'goalsReached', 'goal', 'openTasks', 'overdueTasks'
      )),
      source_kind TEXT NOT NULL CHECK (source_kind IN ('everything', 'type', 'task', 'goal', 'tag')),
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
      CHECK ((measure = 'goal') = (source_kind = 'goal')),
      CHECK (source_kind != 'tag' OR measure NOT IN ('field', 'goal', 'goalsReached'))
    )''');
  }
}

/// Called by catalog migrations; existing definitions/preferences are retained.
void installBuiltinTaskTypes(
  Database db,
  List<TaskType> types, {
  bool initial = false,
}) {
  for (final type in types) {
    if (!type.builtin) throw ArgumentError('Expected built-in type');
    db.execute(
      'INSERT INTO task_types(id,normalized_name,builtin,definition,notice) VALUES (?,?,1,?,?) ON CONFLICT(id) DO NOTHING',
      [
        type.id,
        type.name.toLowerCase(),
        jsonEncode(encodeTaskType(type)),
        initial ? 0 : 1,
      ],
    );
  }
}
