-- index goal_breaks_open_pause
CREATE UNIQUE INDEX goal_breaks_open_pause ON goal_breaks(goal_id) WHERE kind = 'pause' AND until_date IS NULL;

-- index goal_tasks_by_task
CREATE INDEX goal_tasks_by_task ON goal_tasks(task_id, goal_id);

-- index task_activity_logs_by_start
CREATE INDEX task_activity_logs_by_start ON task_activity_logs(recorded_at, id);

-- index task_activity_logs_by_task
CREATE INDEX task_activity_logs_by_task ON task_activity_logs(task_id, recorded_at, id);

-- index task_activity_segments_by_start
CREATE INDEX task_activity_segments_by_start ON task_activity_segments(started_at_utc);

-- index task_occurrence_subtasks_subtask
CREATE INDEX task_occurrence_subtasks_subtask ON task_occurrence_subtasks(task_id, subtask_id);

-- index task_occurrences_visible
CREATE INDEX task_occurrences_visible ON task_occurrences(effective_date, completed, id) WHERE deleted_at_utc IS NULL;

-- index task_participants_participant
CREATE INDEX task_participants_participant ON task_participants(participant_id, task_id);

-- index task_subtasks_active_position
CREATE UNIQUE INDEX task_subtasks_active_position ON task_subtasks(task_id, position) WHERE active = 1;

-- index task_tags_tag
CREATE INDEX task_tags_tag ON task_tags(tag_id, task_id);

-- table calendar_participants
CREATE TABLE calendar_participants(
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL CHECK(length(trim(name)) > 0),
  role TEXT CHECK(role IS NULL OR(length(trim(role)) <= 100)),
  revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0)
);

-- table focus_session
CREATE TABLE focus_session(
  singleton INTEGER PRIMARY KEY CHECK(singleton=1),
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  occurrence_id TEXT REFERENCES task_occurrences(id) ON DELETE CASCADE,
  log_id TEXT NOT NULL,
  phase TEXT NOT NULL CHECK(phase IN('focus', 'shortBreak', 'longBreak')),
  interval_number INTEGER NOT NULL CHECK(interval_number BETWEEN 1 AND 4),
  remaining_ms INTEGER NOT NULL CHECK(remaining_ms>=0),
  ends_at_ms INTEGER,
  running_since_ms INTEGER,
  revision INTEGER NOT NULL DEFAULT 0 CHECK(revision >= 0)
);

-- table goal_breaks
CREATE TABLE goal_breaks(
  id TEXT PRIMARY KEY NOT NULL,
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK(kind IN('break', 'pause')),
  from_date TEXT NOT NULL CHECK(instr(from_date, char(0)) = 0 AND length(from_date) = 10 AND from_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(from_date, 6, 2) BETWEEN '01' AND '12' AND substr(from_date, 9, 2) BETWEEN '01' AND '31'),
  until_date TEXT CHECK(until_date IS NULL OR(instr(until_date, char(0)) = 0 AND length(until_date) = 10 AND until_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(until_date, 6, 2) BETWEEN '01' AND '12' AND substr(until_date, 9, 2) BETWEEN '01' AND '31')),
  CHECK(until_date IS NULL OR until_date >= from_date),
  CHECK(kind = 'pause' OR until_date IS NOT NULL)
);

-- table goal_targets
CREATE TABLE goal_targets(
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  effective_from TEXT NOT NULL CHECK(instr(effective_from, char(0)) = 0 AND length(effective_from) = 10 AND effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(effective_from, 6, 2) BETWEEN '01' AND '12' AND substr(effective_from, 9, 2) BETWEEN '01' AND '31'),
  target REAL NOT NULL CHECK(typeof(target) = 'real' AND target > 0 AND target < 9e999),
  PRIMARY KEY(goal_id, effective_from)
);

-- table goal_tasks
CREATE TABLE goal_tasks(
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  metric_id TEXT CHECK(metric_id IS NULL OR length(trim(metric_id, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  PRIMARY KEY(goal_id, task_id)
);

-- table goals
CREATE TABLE goals(
  id TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL CHECK(instr(title, char(0)) = 0 AND length(title) <= 200 AND length(trim(title, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  description TEXT CHECK(description IS NULL OR(instr(description, char(0)) = 0 AND length(description) <= 10000)),
  measure TEXT NOT NULL CHECK(measure IN('time', 'sessions', 'activeDays', 'occurrences', 'metric', 'completionRate', 'level', 'finishedTasks')),
  unit TEXT CHECK(unit IS NULL OR(instr(unit, char(0)) = 0 AND length(unit) <= 32)),
  cadence TEXT NOT NULL CHECK(cadence IN('week', 'month', 'quarter', 'year', 'fixed')),
  start_date TEXT NOT NULL CHECK(instr(start_date, char(0)) = 0 AND length(start_date) = 10 AND start_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(start_date, 6, 2) BETWEEN '01' AND '12' AND substr(start_date, 9, 2) BETWEEN '01' AND '31'),
  end_date TEXT CHECK(end_date IS NULL OR(instr(end_date, char(0)) = 0 AND length(end_date) = 10 AND end_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(end_date, 6, 2) BETWEEN '01' AND '12' AND substr(end_date, 9, 2) BETWEEN '01' AND '31')),
  state TEXT NOT NULL CHECK(state IN('active', 'paused', 'archived')),
  archived_on TEXT CHECK(archived_on IS NULL OR(instr(archived_on, char(0)) = 0 AND length(archived_on) = 10 AND archived_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(archived_on, 6, 2) BETWEEN '01' AND '12' AND substr(archived_on, 9, 2) BETWEEN '01' AND '31')),
  revision INTEGER NOT NULL DEFAULT 0 CHECK(typeof(revision) = 'integer' AND revision >= 0),
  created_at_utc TEXT NOT NULL,
  direction TEXT NOT NULL DEFAULT 'atLeast' CHECK(direction IN('atLeast', 'atMost')),
  reading TEXT CHECK(reading IN('latest', 'best')),
  source_type_id TEXT,
  source_field_id TEXT,
  CHECK((measure IN('metric', 'level')) =(unit IS NOT NULL)),
  CHECK((measure = 'level') =(reading IS NOT NULL)),
  CHECK(measure NOT IN('completionRate', 'finishedTasks') OR direction = 'atLeast'),
  CHECK(source_type_id IS NULL OR(length(trim(source_type_id, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0 AND measure != 'level')),
  CHECK((source_type_id IS NOT NULL AND measure = 'metric') =(source_field_id IS NOT NULL)),
  CHECK(source_field_id IS NULL OR length(trim(source_field_id, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  CHECK(end_date IS NULL OR(cadence = 'fixed' AND end_date > start_date))
);

-- table indicator_panels
CREATE TABLE indicator_panels(
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL CHECK(instr(name, char(0)) = 0 AND length(name) <= 60 AND length(trim(name, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  period TEXT NOT NULL CHECK(period IN('day', 'week', 'month', 'quarter', 'year')),
  position INTEGER NOT NULL CHECK(typeof(position) = 'integer' AND position >= 0),
  revision INTEGER NOT NULL CHECK(typeof(revision) = 'integer' AND revision >= 0),
  created_at_utc TEXT NOT NULL
);

-- table indicators
CREATE TABLE indicators(
  id TEXT PRIMARY KEY NOT NULL,
  panel_id TEXT NOT NULL REFERENCES indicator_panels(id) ON DELETE CASCADE,
  position INTEGER NOT NULL CHECK(typeof(position) = 'integer' AND position >= 0),
  measure TEXT NOT NULL CHECK(measure IN('completedTasks', 'completionRate', 'trackedTime', 'sessions', 'activeDays', 'field', 'goalsReached', 'goal', 'openTasks', 'overdueTasks')),
  source_kind TEXT NOT NULL CHECK(source_kind IN('everything', 'type', 'task', 'goal', 'tag')),
  source_id TEXT,
  field_type_id TEXT,
  field_id TEXT,
  view TEXT NOT NULL CHECK(view IN('number', 'overTime', 'ranking', 'progress', 'list')),
  period TEXT CHECK(period IS NULL OR period IN('day', 'week', 'month', 'quarter', 'year')),
  wide INTEGER NOT NULL CHECK(wide IN(0, 1)),
  name TEXT CHECK(name IS NULL OR(instr(name, char(0)) = 0 AND length(name) <= 60 AND length(trim(name, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0)),
  UNIQUE(panel_id, position),
  CHECK((source_kind = 'everything') =(source_id IS NULL)),
  CHECK((measure = 'field') =(field_type_id IS NOT NULL)),
  CHECK((measure = 'field') =(field_id IS NOT NULL)),
  CHECK((measure = 'goal') =(source_kind = 'goal')),
  CHECK(source_kind != 'tag' OR measure NOT IN('field', 'goal', 'goalsReached'))
);

-- table local_profile
CREATE TABLE local_profile(
  slot INTEGER PRIMARY KEY CHECK(slot=1),
  id TEXT NOT NULL UNIQUE CHECK(length(trim(id))>0),
  display_name TEXT NOT NULL CHECK(display_name=trim(display_name) AND length(display_name) BETWEEN 1 AND 100),
  appearance TEXT NOT NULL CHECK(appearance IN('system', 'light', 'dark')),
  language TEXT NOT NULL CHECK(language IN('device', 'enUs', 'ptBr')),
  avatar_png BLOB CHECK(avatar_png IS NULL OR(typeof(avatar_png)='blob' AND length(avatar_png) BETWEEN 1 AND 5242880)),
  revision INTEGER NOT NULL CHECK(revision>=0)
);

-- table migrations
CREATE TABLE migrations(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  migration TEXT NOT NULL UNIQUE,
  batch INTEGER NOT NULL CHECK(batch > 0)
);

-- table notification_ids
CREATE TABLE notification_ids(
  id INTEGER PRIMARY KEY AUTOINCREMENT CHECK(id BETWEEN 1 AND 2147483647),
  occurrence_id TEXT NOT NULL UNIQUE CHECK(length(trim(occurrence_id)) BETWEEN 1 AND 100)
);

-- table notification_settings
CREATE TABLE notification_settings(
  slot INTEGER PRIMARY KEY CHECK(slot=1),
  enabled INTEGER NOT NULL CHECK(enabled IN(0, 1))
);

-- table person_categories
CREATE TABLE person_categories(
  participant_id TEXT NOT NULL REFERENCES calendar_participants(id) ON DELETE CASCADE,
  category TEXT NOT NULL CHECK(category IN('work', 'household', 'creative', 'family')),
  PRIMARY KEY(participant_id, category)
);

-- table sqlite_sequence
CREATE TABLE sqlite_sequence(
  name,
  seq
);

-- table tags
CREATE TABLE tags(
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL CHECK(instr(name, char(0)) = 0 AND length(name) <= 32 AND length(trim(name, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  normalized_name TEXT NOT NULL UNIQUE CHECK(instr(normalized_name, char(0)) = 0 AND length(normalized_name) <= 32 AND length(trim(normalized_name, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0 AND normalized_name = trim(normalized_name, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279)))
);

-- table task_activity_logs
CREATE TABLE task_activity_logs(
  id TEXT PRIMARY KEY NOT NULL,
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  occurrence_id TEXT REFERENCES task_occurrences(id) ON DELETE SET NULL,
  recorded_at TEXT NOT NULL,
  revision INTEGER NOT NULL CHECK(revision>=0),
  payload TEXT NOT NULL CHECK(json_valid(payload))
);

-- table task_activity_segments
CREATE TABLE task_activity_segments(
  log_id TEXT NOT NULL REFERENCES task_activity_logs(id) ON DELETE CASCADE,
  position INTEGER NOT NULL CHECK(position >= 0),
  started_at_utc TEXT NOT NULL,
  ended_at_utc TEXT NOT NULL CHECK(ended_at_utc > started_at_utc),
  PRIMARY KEY(log_id, position)
);

-- table task_occurrence_subtasks
CREATE TABLE task_occurrence_subtasks(
  task_id TEXT NOT NULL,
  occurrence_id TEXT NOT NULL,
  subtask_id TEXT NOT NULL,
  completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN(0, 1)),
  PRIMARY KEY(occurrence_id, subtask_id),
  FOREIGN KEY(task_id, occurrence_id) REFERENCES task_occurrences(task_id, id) ON DELETE CASCADE,
  FOREIGN KEY(task_id, subtask_id) REFERENCES task_subtasks(task_id, id) ON DELETE CASCADE
);

-- table task_occurrences
CREATE TABLE task_occurrences(
  id TEXT PRIMARY KEY NOT NULL,
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  scheduled_date TEXT NOT NULL CHECK(instr(scheduled_date, char(0)) = 0 AND length(scheduled_date) = 10 AND scheduled_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(scheduled_date, 6, 2) BETWEEN '01' AND '12' AND substr(scheduled_date, 9, 2) BETWEEN '01' AND '31'),
  effective_date TEXT NOT NULL CHECK(instr(effective_date, char(0)) = 0 AND length(effective_date) = 10 AND effective_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(effective_date, 6, 2) BETWEEN '01' AND '12' AND substr(effective_date, 9, 2) BETWEEN '01' AND '31'),
  start_minute INTEGER,
  end_minute INTEGER,
  reminder_minutes_before INTEGER,
  completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN(0, 1)),
  completed_at_utc TEXT,
  deleted_at_utc TEXT,
  is_schedule_exception INTEGER NOT NULL DEFAULT 0 CHECK(is_schedule_exception IN(0, 1)),
  revision INTEGER NOT NULL DEFAULT 0 CHECK(typeof(revision) = 'integer' AND revision >= 0),
  UNIQUE(task_id, scheduled_date),
  UNIQUE(task_id, id),
  CHECK(completed = 1 OR completed_at_utc IS NULL),
  CHECK((start_minute IS NULL AND end_minute IS NULL) OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND typeof(start_minute) = 'integer' AND typeof(end_minute) = 'integer' AND start_minute >= 0 AND start_minute < end_minute AND end_minute < 1440)),
  CHECK(reminder_minutes_before IS NULL OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND reminder_minutes_before IN(0, 5, 15, 30, 60)))
);

-- table task_participants
CREATE TABLE task_participants(
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  participant_id TEXT NOT NULL REFERENCES calendar_participants(id) ON DELETE CASCADE,
  PRIMARY KEY(task_id, participant_id)
);

-- table task_schedule_history
CREATE TABLE task_schedule_history(
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  effective_from TEXT NOT NULL CHECK(instr(effective_from, char(0)) = 0 AND length(effective_from) = 10 AND effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(effective_from, 6, 2) BETWEEN '01' AND '12' AND substr(effective_from, 9, 2) BETWEEN '01' AND '31'),
  effective_until TEXT NOT NULL CHECK(instr(effective_until, char(0)) = 0 AND length(effective_until) = 10 AND effective_until GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(effective_until, 6, 2) BETWEEN '01' AND '12' AND substr(effective_until, 9, 2) BETWEEN '01' AND '31'),
  start_date TEXT NOT NULL CHECK(instr(start_date, char(0)) = 0 AND length(start_date) = 10 AND start_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(start_date, 6, 2) BETWEEN '01' AND '12' AND substr(start_date, 9, 2) BETWEEN '01' AND '31'),
  cadence TEXT NOT NULL CHECK(cadence IN('one-time', 'daily', 'weekly')),
  recurrence_enabled INTEGER NOT NULL CHECK(recurrence_enabled IN(0, 1)),
  weekday_mask INTEGER NOT NULL CHECK(typeof(weekday_mask) = 'integer' AND weekday_mask BETWEEN 0 AND 127),
  start_minute INTEGER,
  end_minute INTEGER,
  reminder_minutes_before INTEGER,
  PRIMARY KEY(task_id, effective_from),
  CHECK(effective_until > effective_from),
  CHECK(cadence <> 'one-time' OR recurrence_enabled = 0),
  CHECK((cadence = 'weekly' AND recurrence_enabled = 1 AND weekday_mask > 0) OR((cadence <> 'weekly' OR recurrence_enabled = 0) AND weekday_mask = 0)),
  CHECK((start_minute IS NULL AND end_minute IS NULL) OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND typeof(start_minute) = 'integer' AND typeof(end_minute) = 'integer' AND start_minute >= 0 AND start_minute < end_minute AND end_minute < 1440)),
  CHECK(reminder_minutes_before IS NULL OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND reminder_minutes_before IN(0, 5, 15, 30, 60)))
);

-- table task_subtasks
CREATE TABLE task_subtasks(
  id TEXT PRIMARY KEY NOT NULL,
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK(instr(title, char(0)) = 0 AND length(title) <= 200 AND length(trim(title, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  position INTEGER NOT NULL CHECK(typeof(position) = 'integer' AND position >= 0),
  active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0, 1)),
  UNIQUE(task_id, id)
);

-- table task_tags
CREATE TABLE task_tags(
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
  PRIMARY KEY(task_id, tag_id)
);

-- table task_types
CREATE TABLE task_types(
  id TEXT PRIMARY KEY NOT NULL,
  normalized_name TEXT NOT NULL UNIQUE CHECK(length(normalized_name) BETWEEN 1 AND 64),
  builtin INTEGER NOT NULL CHECK(builtin IN(0, 1)),
  revision INTEGER NOT NULL DEFAULT 0 CHECK(revision>=0),
  hidden INTEGER NOT NULL DEFAULT 0 CHECK(hidden IN(0, 1)),
  notice INTEGER NOT NULL DEFAULT 0 CHECK(notice IN(0, 1)),
  definition TEXT NOT NULL CHECK(json_valid(definition))
);

-- table task_weekdays
CREATE TABLE task_weekdays(
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  weekday INTEGER NOT NULL CHECK(typeof(weekday) = 'integer' AND weekday BETWEEN 1 AND 7),
  PRIMARY KEY(task_id, weekday)
);

-- table tasks
CREATE TABLE tasks(
  id TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL CHECK(instr(title, char(0)) = 0 AND length(title) <= 200 AND length(trim(title, char(9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288, 65279))) > 0),
  notes TEXT CHECK(notes IS NULL OR(instr(notes, char(0)) = 0 AND length(notes) <= 10000)),
  priority TEXT NOT NULL DEFAULT 'low' CHECK(priority IN('low', 'medium', 'high')),
  cadence TEXT NOT NULL DEFAULT 'one-time' CHECK(cadence IN('one-time', 'daily', 'weekly')),
  recurrence_enabled INTEGER NOT NULL DEFAULT 0 CHECK(recurrence_enabled IN(0, 1)),
  start_date TEXT NOT NULL CHECK(instr(start_date, char(0)) = 0 AND length(start_date) = 10 AND start_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(start_date, 6, 2) BETWEEN '01' AND '12' AND substr(start_date, 9, 2) BETWEEN '01' AND '31'),
  rule_effective_date TEXT CHECK(rule_effective_date IS NULL OR(instr(rule_effective_date, char(0)) = 0 AND length(rule_effective_date) = 10 AND rule_effective_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND substr(rule_effective_date, 6, 2) BETWEEN '01' AND '12' AND substr(rule_effective_date, 9, 2) BETWEEN '01' AND '31')),
  start_minute INTEGER,
  end_minute INTEGER,
  reminder_minutes_before INTEGER,
  streak_enabled INTEGER NOT NULL DEFAULT 0 CHECK(streak_enabled IN(0, 1)),
  day_period TEXT CHECK(day_period IS NULL OR day_period IN('morning', 'afternoon', 'evening')),
  revision INTEGER NOT NULL DEFAULT 0 CHECK(typeof(revision) = 'integer' AND revision >= 0),
  created_at_utc TEXT,
  updated_at_utc TEXT,
  tracking_setup TEXT NOT NULL DEFAULT '{}' CHECK(json_valid(tracking_setup)),
  CHECK(cadence <> 'one-time' OR recurrence_enabled = 0),
  CHECK(streak_enabled = 0 OR(cadence = 'daily' AND recurrence_enabled = 1)),
  CHECK(day_period IS NULL OR cadence = 'daily'),
  CHECK((start_minute IS NULL AND end_minute IS NULL) OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND typeof(start_minute) = 'integer' AND typeof(end_minute) = 'integer' AND start_minute >= 0 AND start_minute < end_minute AND end_minute < 1440)),
  CHECK(reminder_minutes_before IS NULL OR(start_minute IS NOT NULL AND end_minute IS NOT NULL AND reminder_minutes_before IN(0, 5, 15, 30, 60)))
);
