import GRDB
import LorvexDomain
import LorvexStore

struct TaskWorkSessionApplier: EntityApplier {
  var handledEntityTypes: [String] { [EntityKind.taskWorkSession.asString] }

  func applyUpsert(
    _ db: Database, envelope: SyncEnvelope, tieBreak: LwwTieBreak, applyTs: String
  ) throws -> EntityApplyOutcome {
    let object = try ApplyJSON.parseObject(envelope.payload)
    let entity = EntityName.taskWorkSession
    func string(_ key: String) throws -> String {
      try ApplyJSON.requiredStr(object, key, entity: entity)
    }
    let review = try ApplyJSON.requiredInt64(object, "needs_review", entity: entity)
    guard review == 0 || review == 1 else {
      throw ApplyError.invalidPayload("task_work_session needs_review must be 0 or 1")
    }
    let record = TaskWorkSessionRecord(
      id: envelope.entityId, taskId: try string("task_id"), listId: try string("list_id"),
      listName: try string("list_name"), startedAt: try string("started_at"),
      endedAt: try ApplyJSON.optionalStr(object, "ended_at", entity: entity),
      needsReview: review == 1,
      sourceDeviceId: try string("source_device_id"), version: envelope.version.description,
      createdAt: try string("created_at"), updatedAt: try string("updated_at"))
    do { _ = try record.validated() } catch {
      throw ApplyError.invalidPayload("Invalid task work session")
    }
    let sql = LwwUpsertSpec(
      table: "task_work_sessions",
      columns: SyncEntityDescriptor.require(.taskWorkSession).plainColumns,
      conflict: ["id"], tieBreak: tieBreak
    ).buildSQL()
    do {
      try db.execute(
        sql: sql,
        arguments: [
          "id": record.id, "task_id": record.taskId, "list_id": record.listId,
          "list_name": record.listName, "started_at": record.startedAt, "ended_at": record.endedAt,
          "needs_review": review, "source_device_id": record.sourceDeviceId,
          "version": record.version, "created_at": record.createdAt, "updated_at": record.updatedAt,
        ])
    } catch { throw ApplyError.lift(error) }
    return .applied
  }

  func applyDelete(
    _ db: Database, envelope: SyncEnvelope, applyTs: String
  ) throws -> EntityApplyOutcome {
    try ApplyLww.lwwGatedDelete(
      db, table: "task_work_sessions", pkColumns: ["id"], pkValues: [envelope.entityId],
      incomingVersion: envelope.version.description)
    return .applied
  }
}
