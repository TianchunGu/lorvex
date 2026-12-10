-- Work intervals are independent synced children of a task.
CREATE TABLE task_work_sessions (
    id TEXT PRIMARY KEY NOT NULL,
    task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    list_id TEXT NOT NULL,
    list_name TEXT NOT NULL,
    started_at TEXT NOT NULL CHECK (length(started_at) = 24),
    ended_at TEXT CHECK (ended_at IS NULL OR (length(ended_at) = 24 AND ended_at >= started_at)),
    needs_review INTEGER NOT NULL DEFAULT 0 CHECK (needs_review IN (0, 1)),
    source_device_id TEXT NOT NULL,
    version TEXT NOT NULL CHECK (
        length(version) = 35 AND substr(version, 14, 1) = '_'
        AND substr(version, 19, 1) = '_'
        AND substr(version, 1, 13) <= '9999913599999'
        AND substr(version, 1, 13) NOT GLOB '*[^0-9]*'
        AND substr(version, 15, 4) NOT GLOB '*[^0-9]*'
        AND substr(version, 20, 16) NOT GLOB '*[^0-9a-f]*'
    ),
    created_at TEXT NOT NULL CHECK (length(created_at) = 24),
    updated_at TEXT NOT NULL CHECK (length(updated_at) = 24)
) STRICT;
CREATE INDEX idx_task_work_sessions_task ON task_work_sessions(task_id, started_at, id);
CREATE INDEX idx_task_work_sessions_time ON task_work_sessions(started_at, ended_at);
-- Transaction-local handoff from transport-free workflows to the canonical
-- service outbox/audit writer. A committed service transaction always drains it.
CREATE TABLE local_work_session_changes (
    entity_type TEXT NOT NULL CHECK (entity_type IN ('task', 'task_work_session')),
    entity_id TEXT NOT NULL,
    before_json TEXT,
    PRIMARY KEY (entity_type, entity_id)
) STRICT;

CREATE TABLE sync_tombstones_rebuilt (
    entity_type TEXT NOT NULL CHECK (
        entity_type IN (
            'task', 'list', 'habit', 'tag', 'calendar_event', 'preference',
            'memory', 'daily_review', 'daily_briefing',
            'task_reminder', 'task_checklist_item', 'habit_reminder_policy',
            'task_tag', 'task_dependency', 'task_calendar_event_link',
            'habit_completion', 'habit_skip', 'task_delegation', 'task_work_session'
        )
    ),
    entity_id   TEXT NOT NULL,
    version     TEXT NOT NULL CHECK (
        length(version) = 35 AND substr(version, 14, 1) = '_' AND substr(version, 19, 1) = '_'
        AND substr(version, 1, 13) <= '9999913599999'
        AND substr(version, 1, 13) NOT GLOB '*[^0-9]*'
        AND substr(version, 15, 4) NOT GLOB '*[^0-9]*'
        AND substr(version, 20, 16) NOT GLOB '*[^0-9a-f]*'
    ),
    deleted_at  TEXT NOT NULL,
    PRIMARY KEY (entity_type, entity_id)
) STRICT;

INSERT INTO sync_tombstones_rebuilt (entity_type, entity_id, version, deleted_at)
SELECT entity_type, entity_id, version, deleted_at FROM sync_tombstones;

DROP TABLE sync_tombstones;
ALTER TABLE sync_tombstones_rebuilt RENAME TO sync_tombstones;

CREATE INDEX idx_sync_tombstones_version
    ON sync_tombstones(version);
