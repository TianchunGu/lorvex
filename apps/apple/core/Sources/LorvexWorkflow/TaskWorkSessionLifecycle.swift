import Foundation
import GRDB
import LorvexDomain
import LorvexStore

/// The local change journal lets the host enqueue and audit workflow effects
/// inside the same transaction without making workflows depend on transport.
public enum TaskWorkSessionLifecycle {
  @discardableResult
  public static func begin(
    _ db: Database, taskId: String, now: String, version: String, alreadyStarted: Bool = false
  ) throws -> Bool {
    precondition(db.isInsideTransaction)
    guard let timestamp = SyncTimestamp.parse(now) else {
      throw StoreError.invariant("Invalid work session instant")
    }
    let now = timestamp.asString
    let exists =
      try Bool.fetchOne(
        db,
        sql:
          "SELECT EXISTS(SELECT 1 FROM task_work_sessions WHERE task_id = ? AND ended_at IS NULL)",
        arguments: [taskId]) ?? false
    if exists && alreadyStarted { return false }
    if exists {
      for record in try TaskWorkSessionRepo.all(db, taskId: taskId) where record.endedAt == nil {
        try end(db, id: record.id, now: now, version: version, needsReview: true)
      }
    }

    let others = try String.fetchAll(
      db, sql: "SELECT id FROM tasks WHERE status = 'in_progress' AND id <> ? ORDER BY id",
      arguments: [taskId])
    for other in others {
      try recordChange(
        db, kind: .task, id: other,
        before: TaskResponse.loadEnrichedTaskJSON(db, taskId: TaskId(trusted: other)))
      let count = try LifecycleWriteStatus.writeStatusAndMetadata(
        db, taskId: TaskId(trusted: other), oldStatus: .inProgress, newStatus: .open,
        now: now, version: version)
      if count == 0 { throw StoreError.staleVersion(entity: "task", id: other) }
    }
    // Also seal a remote interval whose task was paused by an older client.
    for record in try TaskWorkSessionRepo.all(db) where record.endedAt == nil {
      try end(db, id: record.id, now: now, version: version)
    }
    guard
      let task = try Row.fetchOne(
        db,
        sql:
          "SELECT t.list_id, l.name FROM tasks t JOIN lists l ON l.id = t.list_id WHERE t.id = ?",
        arguments: [taskId])
    else { throw StoreError.invariant("Work session parent task is missing") }
    let deviceId = try SyncCheckpoints.getOrCreateDeviceId(db)
    let id = EntityID.newEntityIDString()
    try db.execute(
      sql: """
        INSERT INTO task_work_sessions
          (id, task_id, list_id, list_name, started_at, ended_at, needs_review,
           source_device_id, version, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, NULL, 0, ?, ?, ?, ?)
        """,
      arguments: [
        id, taskId, task["list_id"] as String,
        task["name"] as String, now, deviceId, version, now, now,
      ])
    try recordChange(db, kind: .taskWorkSession, id: id, before: nil)
    return true
  }

  public static func end(
    _ db: Database, id: String, now: String, version: String, needsReview: Bool = false
  ) throws {
    guard let timestamp = SyncTimestamp.parse(now) else {
      throw StoreError.invariant("Invalid work session instant")
    }
    let now = timestamp.asString
    guard let original = try TaskWorkSessionRepo.get(db, id: id), original.endedAt == nil else {
      return
    }
    try recordChange(
      db, kind: .taskWorkSession, id: id,
      before: original.jsonValue)
    try db.execute(
      sql: """
        UPDATE task_work_sessions
        SET ended_at = MAX(started_at, ?), needs_review = ?, version = ?, updated_at = ?
        WHERE id = ? AND ended_at IS NULL AND ? > version
        """,
      arguments: [
        now, (needsReview || original.needsReview || now < original.startedAt) ? 1 : 0, version,
        now, id, version,
      ])
    if db.changesCount == 0, let record = try TaskWorkSessionRepo.get(db, id: id),
      record.endedAt == nil
    {
      throw StoreError.staleVersion(entity: "task_work_session", id: id)
    }
  }

  public static func endTask(
    _ db: Database, taskId: String, now: String, version: String
  ) throws {
    for record in try TaskWorkSessionRepo.all(db, taskId: taskId) where record.endedAt == nil {
      try end(db, id: record.id, now: now, version: version)
    }
  }

  public static func recordChange(
    _ db: Database, kind: EntityKind, id: String, before: JSONValue?
  ) throws {
    let raw = try before.map { try canonicalizeJSON($0) }
    try db.execute(
      sql:
        "INSERT OR IGNORE INTO local_work_session_changes(entity_type, entity_id, before_json) VALUES (?, ?, ?)",
      arguments: [kind.asString, id, raw])
  }

}
