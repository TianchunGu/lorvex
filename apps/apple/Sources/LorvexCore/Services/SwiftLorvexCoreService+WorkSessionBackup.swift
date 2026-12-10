import Foundation
import GRDB
import LorvexDomain
import LorvexStore
import LorvexSync
import LorvexWorkflow

extension SwiftLorvexCoreService {
  static func workSessionBackup(_ db: Database) throws -> WorkSessionBackup {
    let records = try TaskWorkSessionRepo.all(db)
    let deaths = try Row.fetchAll(
      db,
      sql: """
        SELECT entity_id, version, deleted_at FROM sync_tombstones
        WHERE entity_type = 'task_work_session' ORDER BY entity_id
        """
    ).map { row in
      NativeTaskTombstoneSnapshot(
        entityType: .taskWorkSession, entityID: row["entity_id"],
        version: try Hlc.parseCanonical(row["version"]), deletedAt: row["deleted_at"])
    }
    let shadows = try PayloadShadow.listShadows(db).filter { $0.entityType == .taskWorkSession }
      .map { row in
        NativeTaskPayloadShadowSnapshot(
          entityType: .taskWorkSession, entityID: row.entityID,
          baseVersion: try Hlc.parseCanonical(row.baseVersion),
          payloadSchemaVersion: UInt32(row.payloadSchemaVersion),
          rawPayloadJSON: row.rawPayloadJSON, sourceDeviceID: row.sourceDeviceID,
          updatedAt: row.updatedAt)
      }
    return WorkSessionBackup(records: records, tombstones: deaths, payloadShadows: shadows)
  }

  public func importWorkSessionBackup(_ history: WorkSessionBackup) async throws
    -> WorkSessionBackup
  {
    try withWrite { db, hlc, deviceId in
      let parents = Set(try String.fetchAll(db, sql: "SELECT id FROM tasks"))
      try history.validate(taskIDs: parents)
      let registry = EntityApplierRegistry(appliers: EntityApplierRegistry.defaultEntityAppliers())
      var restoredVersions: [String: String] = [:]
      for var record in history.records {
        let before = try TaskWorkSessionRepo.get(db, id: record.id)
        if let before, before.version >= record.version { continue }
        if record.endedAt == nil {
          // A backup cannot prove that work is still happening. Confirmation
          // is an explicit local restore decision, stamped above the archive.
          record.needsReview = true
          record.version = try VersionFloor.mint(
            hlc: hlc, existingVersion: record.version,
            entityType: EntityName.taskWorkSession, entityId: record.id)
          record.updatedAt = SyncTimestampFormat.syncTimestampNow()
        }
        let envelope = SyncEnvelope(
          entityType: .taskWorkSession, entityId: record.id,
          operation: .upsert, version: try Hlc.parseCanonical(record.version),
          payloadSchemaVersion: LorvexVersion.payloadSchemaVersion,
          payload: try canonicalizeJSON(record.jsonValue), deviceId: deviceId)
        let result = try Apply.applyEnvelope(db, registry: registry, envelope: envelope)
        switch result {
        case .applied:
          guard let current = try TaskWorkSessionRepo.get(db, id: record.id) else {
            throw LorvexCoreError.unsupportedOperation("Restored interval missing")
          }
          restoredVersions[current.id] = current.version
          try enqueueUpsert(
            db, deviceId: deviceId, kind: .taskWorkSession,
            entityId: current.id, version: current.version)
          try writeChangelogRow(
            db,
            ChangelogEntry(
              operation: "import_work_session",
              entityType: EntityName.taskWorkSession, entityId: current.id,
              summary: "Restored work interval", before: before?.jsonValue, after: current.jsonValue
            ), deviceId: deviceId)
        case .skipped: break
        default:
          throw LorvexCoreError.validation(
            field: "work_sessions", message: "Work history could not be restored atomically")
        }
      }
      for death in history.tombstones {
        let before = try TaskWorkSessionRepo.get(db, id: death.entityID)
        let payload = JSONValue.object(["version": .string(death.version.description)])
        let envelope = SyncEnvelope(
          entityType: .taskWorkSession, entityId: death.entityID,
          operation: .delete, version: death.version,
          payloadSchemaVersion: LorvexVersion.payloadSchemaVersion,
          payload: try canonicalizeJSON(payload), deviceId: deviceId)
        let result = try Apply.applyEnvelope(db, registry: registry, envelope: envelope)
        switch result {
        case .applied:
          try enqueueDelete(
            db, deviceId: deviceId, kind: .taskWorkSession, entityId: death.entityID,
            payload: payload, version: death.version.description)
          try writeChangelogRow(
            db,
            ChangelogEntry(
              operation: "import_work_session_delete",
              entityType: EntityName.taskWorkSession, entityId: death.entityID,
              summary: "Restored deleted work interval", before: before?.jsonValue, after: nil),
            deviceId: deviceId)
        case .skipped: break
        default:
          throw LorvexCoreError.validation(
            field: "work_sessions",
            message: "Work deletion history could not be restored atomically")
        }
      }
      for shadow in history.payloadShadows {
        guard let current = try TaskWorkSessionRepo.get(db, id: shadow.entityID),
          current.version == shadow.baseVersion.description
            || restoredVersions[shadow.entityID] == current.version
        else { continue }
        // Replaying an older archive must not downgrade a same-clock shadow
        // already learned from a newer peer. Keep the existing tie winner.
        if let existing = try PayloadShadow.getShadow(db, entityType: EntityName.taskWorkSession,
          entityID: shadow.entityID), existing.baseVersion >= current.version,
          existing.payloadSchemaVersion >= Int(shadow.payloadSchemaVersion)
        { continue }
        try PayloadShadow.restoreShadow(
          db,
          row: .init(
            entityType: .taskWorkSession,
            entityID: shadow.entityID, baseVersion: current.version,
            payloadSchemaVersion: Int(shadow.payloadSchemaVersion),
            rawPayloadJSON: shadow.rawPayloadJSON,
            sourceDeviceID: shadow.sourceDeviceID, updatedAt: shadow.updatedAt))
        try enqueueUpsert(
          db, deviceId: deviceId, kind: .taskWorkSession,
          entityId: shadow.entityID, version: current.version)
      }
      return try Self.workSessionBackup(db)
    }
  }
}
