import Foundation
import GRDB
import LorvexDomain
import LorvexStore
import LorvexSync

extension SwiftLorvexCoreService {
  public func loadWorkSessionTaskChoices() async throws -> [WorkSessionTaskChoice] {
    try read { db in
      try Row.fetchAll(
        db,
        sql: """
          SELECT t.id, t.title, t.list_id, l.name FROM tasks t JOIN lists l ON l.id = t.list_id
          ORDER BY t.title COLLATE NOCASE, l.name, t.id
          """
      ).map {
        WorkSessionTaskChoice(id: $0["id"], title: $0["title"], listID: $0["list_id"], listName: $0["name"])
      }
    }
  }

  public func createWorkSession(taskID: String, startedAt: Date, endedAt: Date, allowOverlap: Bool)
    async throws -> LorvexWorkSession
  {
    try withWrite { db, hlc, deviceId in
      let now = wallClock()
      let start = SyncTimestamp(date: startedAt)
      let end = SyncTimestamp(date: endedAt)
      guard start < end, endedAt <= now else {
        throw LorvexCoreError.validation(
          field: "ended_at",
          message: "End must be after start and cannot be in the future.")
      }
      guard
        let task = try Row.fetchOne(
          db,
          sql: """
            SELECT t.title, t.list_id, l.name FROM tasks t JOIN lists l ON l.id = t.list_id WHERE t.id = ?
            """, arguments: [taskID])
      else {
        throw LorvexCoreError.validation(field: "task_id", message: "Task not found.")
      }
      let timestamp = SyncTimestamp(date: now).asString
      // Only positive-duration intersections count. Canonical UTC timestamps sort chronologically.
      let conflicts = try Row.fetchAll(
        db,
        sql: """
          SELECT s.id, t.title, s.started_at, COALESCE(s.ended_at, ?) AS effective_end
          FROM task_work_sessions s JOIN tasks t ON t.id = s.task_id
          WHERE s.started_at < ? AND effective_end > ? AND effective_end > s.started_at
          ORDER BY s.started_at, s.id
          """, arguments: [timestamp, end.asString, start.asString])
      if !allowOverlap && !conflicts.isEmpty {
        let details = conflicts.map { row in
          "\(row["title"] as String) [\(row["id"] as String)] \(row["started_at"] as String) – \(row["effective_end"] as String)"
        }.joined(separator: "\n")
        throw LorvexCoreError.validation(
          field: "allow_overlap", message: "Conflicting work intervals:\n" + details)
      }
      let id = EntityID.newEntityIDString()
      let version = hlc.nextVersionString()
      try db.execute(
        sql: """
          INSERT INTO task_work_sessions
            (id, task_id, list_id, list_name, started_at, ended_at, needs_review, source_device_id,
             version, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?)
          """,
        arguments: [
          id, taskID, task["list_id"] as String, task["name"] as String, start.asString,
          end.asString,
          deviceId, version, timestamp, timestamp,
        ])
      try enqueueUpsert(
        db, deviceId: deviceId, kind: .taskWorkSession, entityId: id, version: version)
      guard let record = try TaskWorkSessionRepo.get(db, id: id) else {
        throw StoreError.invariant("Missing newly created work interval")
      }
      let after = try OutboxEnqueue.readEntityPayloadSnapshot(
        db, entityType: EntityName.taskWorkSession, entityId: id)
      try writeChangelogRow(
        db,
        ChangelogEntry(
          operation: "create_work_session",
          entityType: EntityName.taskWorkSession, entityId: id,
          summary: "Added historical work interval",
          before: nil, after: after), deviceId: deviceId)
      return LorvexWorkSession(
        record: record, taskTitle: task["title"], hasOverlap: !conflicts.isEmpty,
        hasUnfinishedTaskMismatch: false)
    }
  }
}
