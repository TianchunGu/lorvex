import Foundation
import LorvexDomain

public struct WorkSessionBackup: Codable, Equatable, Sendable {
  public var records: [TaskWorkSessionRecord]
  public var tombstones: [NativeTaskTombstoneSnapshot]
  public var payloadShadows: [NativeTaskPayloadShadowSnapshot]

  public init(
    records: [TaskWorkSessionRecord], tombstones: [NativeTaskTombstoneSnapshot] = [],
    payloadShadows: [NativeTaskPayloadShadowSnapshot] = []
  ) {
    self.records = records
    self.tombstones = tombstones
    self.payloadShadows = payloadShadows
  }

  public var isEmpty: Bool { records.isEmpty && tombstones.isEmpty && payloadShadows.isEmpty }

  func validate(taskIDs: Set<String>) throws {
    var ids: Set<String> = []
    for record in records {
      _ = try record.validated()
      guard taskIDs.contains(record.taskId), ids.insert(record.id).inserted else {
        throw LorvexDataImporter.ImportError.inconsistentBackupContents(
          "Work interval has a missing parent or repeated identity")
      }
    }
    var deaths: Set<String> = []
    for death in tombstones {
      guard death.entityType == .taskWorkSession, SyncEntityId.isCanonicalUuid(death.entityID),
        SyncTimestamp.parse(death.deletedAt)?.asString == death.deletedAt,
        deaths.insert(death.entityID).inserted, !ids.contains(death.entityID)
      else {
        throw LorvexDataImporter.ImportError.inconsistentBackupContents(
          "Invalid work interval deletion history")
      }
    }
    let byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
    var shadows: Set<String> = []
    for shadow in payloadShadows {
      guard shadow.entityType == .taskWorkSession, ids.contains(shadow.entityID),
        shadows.insert(shadow.entityID).inserted, shadow.payloadSchemaVersion > 0,
        byID[shadow.entityID]?.version == shadow.baseVersion.description,
        case .object = JSONValue.parse(shadow.rawPayloadJSON),
        SyncTimestamp.parse(shadow.updatedAt)?.asString == shadow.updatedAt,
        !shadow.sourceDeviceID.isEmpty
      else {
        throw LorvexDataImporter.ImportError.inconsistentBackupContents(
          "Invalid work interval forward-compatible fields")
      }
    }
  }
}
