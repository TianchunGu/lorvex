import Foundation
import GRDB
import LorvexDomain
import LorvexStore
import LorvexSync
import LorvexWorkflow

extension SwiftLorvexCoreService {
  func flushWorkSessionChanges(_ db: Database, hlc: HlcSession, deviceId: String) throws {
    let now = SyncTimestampFormat.syncTimestampNow()
    // Older clients can end/archive a task without knowing its new child kind.
    // Such an unclosed interval needs confirmation, rather than inferred time.
    let orphaned = try String.fetchAll(
      db,
      sql: """
        SELECT s.id FROM task_work_sessions s JOIN tasks t ON t.id = s.task_id
        WHERE s.ended_at IS NULL AND (t.status <> 'in_progress' OR t.archived_at IS NOT NULL)
        """)
    for id in orphaned {
      try TaskWorkSessionLifecycle.end(
        db, id: id, now: now, version: hlc.nextVersionString(), needsReview: true)
    }
    let changes = try Row.fetchAll(
      db,
      sql:
        "SELECT entity_type, entity_id, before_json FROM local_work_session_changes ORDER BY entity_type, entity_id"
    )
    for change in changes {
      let type: String = change["entity_type"]
      let id: String = change["entity_id"]
      guard let kind = EntityKind.parse(type) else { throw UnknownEntityKind(type) }
      let exists =
        kind == .task
        ? try Bool.fetchOne(
          db, sql: "SELECT EXISTS(SELECT 1 FROM tasks WHERE id = ?)", arguments: [id]) ?? false
        : try TaskWorkSessionRepo.get(db, id: id) != nil
      guard exists else { continue }
      let payload = try OutboxEnqueue.readEntityPayloadSnapshot(db, entityType: type, entityId: id)
      let table = kind == .task ? "tasks" : "task_work_sessions"
      guard
        let version = try String.fetchOne(
          db, sql: "SELECT version FROM \(table) WHERE id = ?", arguments: [id])
      else {
        throw StoreError.invariant("Missing work session change")
      }
      try enqueueUpsert(
        db, deviceId: deviceId, kind: kind, entityId: id, version: version,
        registerIntent: kind == .task ? .task(.lifecycle) : nil)
      let before: String? = change["before_json"]
      let beforeValue = try before.map { raw -> JSONValue in
        guard let value = JSONValue.parse(raw) else {
          throw StoreError.invariant("Invalid work session audit journal")
        }
        return value
      }
      try writeChangelogRow(
        db,
        ChangelogEntry(
          operation: kind == .task ? "pause" : "record_work_session", entityType: type,
          entityId: id,
          summary: kind == .task ? "Paused previous task" : "Recorded task work interval",
          before: beforeValue, after: payload), deviceId: deviceId)
    }
    try db.execute(sql: "DELETE FROM local_work_session_changes")
  }

  public func updateWorkSession(
    id: String, startedAt: Date, endedAt: Date
  ) async throws -> LorvexWorkSession {
    guard endedAt >= startedAt, endedAt <= wallClock() else {
      throw LorvexCoreError.validation(
        field: "ended_at", message: "End must follow start and cannot be in the future")
    }
    return try withWrite { db, hlc, deviceId in
      guard let original = try TaskWorkSessionRepo.get(db, id: id) else {
        throw LorvexCoreError.validation(field: "id", message: "Work session not found")
      }
      if original.endedAt == nil {
        try pauseWorkSessionTask(db, hlc: hlc, deviceId: deviceId, taskId: original.taskId)
      }
      let before = try OutboxEnqueue.readEntityPayloadSnapshot(
        db, entityType: EntityName.taskWorkSession, entityId: id)
      let version = try VersionFloor.mint(
        hlc: hlc, existingVersion: original.version,
        entityType: EntityName.taskWorkSession, entityId: id)
      try db.execute(
        sql: """
          UPDATE task_work_sessions SET started_at = ?, ended_at = ?, needs_review = 0, version = ?, updated_at = ?
          WHERE id = ?
          """,
        arguments: [
          SyncTimestamp(date: startedAt).asString, SyncTimestamp(date: endedAt).asString,
          version, SyncTimestampFormat.syncTimestampNow(), id,
        ])
      try enqueueUpsert(
        db, deviceId: deviceId, kind: .taskWorkSession, entityId: id, version: version)
      let after = try OutboxEnqueue.readEntityPayloadSnapshot(
        db, entityType: EntityName.taskWorkSession, entityId: id)
      try writeChangelogRow(
        db,
        ChangelogEntry(
          operation: "update_work_session", entityType: EntityName.taskWorkSession,
          entityId: id, summary: "Corrected work interval", before: before, after: after),
        deviceId: deviceId)
      guard let result = try Self.workSessions(db, now: wallClock()).first(where: { $0.id == id }) else {
        throw LorvexCoreError.validation(field: "id", message: "Work session not found")
      }
      return result
    }
  }

  public func deleteWorkSession(id: String) async throws -> LorvexWorkSession {
    try withWrite { db, hlc, deviceId in
      guard let original = try Self.workSessions(db, now: wallClock()).first(where: { $0.id == id })
      else {
        throw LorvexCoreError.validation(field: "id", message: "Work session not found")
      }
      if original.record.endedAt == nil {
        try pauseWorkSessionTask(db, hlc: hlc, deviceId: deviceId, taskId: original.record.taskId)
      }
      let before = try OutboxEnqueue.readEntityPayloadSnapshot(
        db, entityType: EntityName.taskWorkSession, entityId: id)
      let version = try VersionFloor.mint(
        hlc: hlc, existingVersion: original.record.version,
        entityType: EntityName.taskWorkSession, entityId: id)
      try db.execute(sql: "DELETE FROM task_work_sessions WHERE id = ?", arguments: [id])
      try enqueueDelete(
        db, deviceId: deviceId, kind: .taskWorkSession, entityId: id, payload: before,
        version: version)
      try writeChangelogRow(
        db,
        ChangelogEntry(
          operation: "delete_work_session", entityType: EntityName.taskWorkSession,
          entityId: id, summary: "Removed work interval", before: before, after: nil),
        deviceId: deviceId)
      return original
    }
  }

  public func interruptWorkSessions(at date: Date, requiresReview: Bool) async throws
    -> [LorvexWorkSession]
  {
    try withWrite { db, hlc, deviceId in
      let cutoff = SyncTimestamp(date: date).asString
      let records = try TaskWorkSessionRepo.all(db).filter {
        $0.sourceDeviceId == deviceId && $0.startedAt <= cutoff
          && (requiresReview
            ? $0.endedAt == nil : ($0.endedAt == nil || ($0.endedAt ?? "") > cutoff))
      }
      for record in records {
        if record.endedAt == nil {
          try TaskWorkSessionLifecycle.end(
            db, id: record.id, now: cutoff,
            version: hlc.nextVersionString(), needsReview: requiresReview)
          try pauseWorkSessionTask(db, hlc: hlc, deviceId: deviceId, taskId: record.taskId)
        } else {
          // If sleep suspended the callback, a task switch after wake may have
          // closed this interval already. Trim that interval at the observed
          // sleep instant without pausing work begun after wake.
          try TaskWorkSessionLifecycle.recordChange(
            db, kind: .taskWorkSession,
            id: record.id, before: record.jsonValue)
          let version = try VersionFloor.mint(
            hlc: hlc, existingVersion: record.version,
            entityType: EntityName.taskWorkSession, entityId: record.id)
          try db.execute(
            sql:
              "UPDATE task_work_sessions SET ended_at = ?, version = ?, updated_at = ? WHERE id = ?",
            arguments: [cutoff, version, SyncTimestampFormat.syncTimestampNow(), record.id])
        }
      }
      return try Self.workSessions(db, now: date).filter { session in
        records.contains { $0.id == session.id }
      }
    }
  }

  private func pauseWorkSessionTask(
    _ db: Database, hlc: HlcSession, deviceId: String, taskId: String
  ) throws {
    let status = try String.fetchOne(
      db, sql: "SELECT status FROM tasks WHERE id = ?", arguments: [taskId])
    guard status == StatusName.inProgress else { return }
    let before = try TaskResponse.loadEnrichedTaskJSON(db, taskId: TaskId(trusted: taskId))
    let result = try LifecycleTransitions.applyLifecycleTransition(
      db, taskId: TaskId(trusted: taskId), oldStatus: .inProgress, newStatus: .open,
      now: SyncTimestampFormat.syncTimestampNow(), reminderVersion: hlc.nextVersionString())
    try flushLifecyclePlan(db, hlc: hlc, deviceId: deviceId, plan: .from(transition: result))
    try enqueueUpsert(db, hlc: hlc, deviceId: deviceId, kind: .task, entityId: taskId)
    let after = try TaskResponse.loadEnrichedTaskJSON(db, taskId: TaskId(trusted: taskId))
    try writeChangelogRow(
      db,
      ChangelogEntry(
        operation: "pause", entityId: taskId,
        summary: "Paused task work", before: before, after: after), deviceId: deviceId)
  }
}
