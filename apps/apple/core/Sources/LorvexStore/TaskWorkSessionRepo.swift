import GRDB
import LorvexDomain

public enum TaskWorkSessionRepo {
  public static let columns =
    "id, task_id, list_id, list_name, started_at, ended_at, needs_review, source_device_id, version, created_at, updated_at"

  public static func decode(_ row: Row) -> TaskWorkSessionRecord {
    TaskWorkSessionRecord(
      id: row["id"], taskId: row["task_id"], listId: row["list_id"], listName: row["list_name"],
      startedAt: row["started_at"], endedAt: row["ended_at"],
      needsReview: (row["needs_review"] as Int64) != 0,
      sourceDeviceId: row["source_device_id"], version: row["version"],
      createdAt: row["created_at"], updatedAt: row["updated_at"])
  }

  public static func all(_ db: Database, taskId: String? = nil) throws -> [TaskWorkSessionRecord] {
    let predicate = taskId == nil ? "" : " WHERE task_id = ?"
    return try Row.fetchAll(
      db, sql: "SELECT \(columns) FROM task_work_sessions\(predicate) ORDER BY started_at, id",
      arguments: taskId.map { StatementArguments([$0]) } ?? StatementArguments()
    )
    .map(decode)
  }

  public static func get(_ db: Database, id: String) throws -> TaskWorkSessionRecord? {
    try Row.fetchOne(
      db, sql: "SELECT \(columns) FROM task_work_sessions WHERE id = ?", arguments: [id]
    )
    .map(decode)
  }
}
