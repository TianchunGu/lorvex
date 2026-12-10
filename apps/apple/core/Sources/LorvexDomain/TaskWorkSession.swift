import Foundation

public struct TaskWorkSessionRecord: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  public var taskId: String
  public var listId: String
  public var listName: String
  public var startedAt: String
  public var endedAt: String?
  public var needsReview: Bool
  public var sourceDeviceId: String
  public var version: String
  public var createdAt: String
  public var updatedAt: String

  public init(
    id: String, taskId: String, listId: String, listName: String, startedAt: String,
    endedAt: String?, needsReview: Bool, sourceDeviceId: String, version: String,
    createdAt: String, updatedAt: String
  ) {
    self.id = id
    self.taskId = taskId
    self.listId = listId
    self.listName = listName
    self.startedAt = startedAt
    self.endedAt = endedAt
    self.needsReview = needsReview
    self.sourceDeviceId = sourceDeviceId
    self.version = version
    self.createdAt = createdAt
    self.updatedAt = updatedAt
  }

  public var jsonValue: JSONValue {
    .object([
      "id": .string(id), "task_id": .string(taskId), "list_id": .string(listId),
      "list_name": .string(listName), "started_at": .string(startedAt),
      "ended_at": endedAt.map(JSONValue.string) ?? .null,
      "needs_review": .int(needsReview ? 1 : 0), "source_device_id": .string(sourceDeviceId),
      "version": .string(version), "created_at": .string(createdAt),
      "updated_at": .string(updatedAt),
    ])
  }

  public func validated() throws -> Self {
    guard SyncEntityId.isCanonicalUuid(id), SyncEntityId.isCanonicalUuid(taskId),
      !listId.isEmpty, !listName.isEmpty,
      let start = SyncTimestamp.parse(startedAt), start.asString == startedAt,
      SyncTimestamp.parse(createdAt)?.asString == createdAt,
      SyncTimestamp.parse(updatedAt)?.asString == updatedAt,
      !sourceDeviceId.isEmpty
    else { throw ValidationFailure.invalidRecord }
    _ = try Hlc.parseCanonical(version)
    if let endedAt {
      guard let end = SyncTimestamp.parse(endedAt), end.asString == endedAt, end >= start
      else { throw ValidationFailure.invalidRecord }
    }
    return self
  }

  public enum ValidationFailure: Error, Sendable {
    case invalidRecord
  }
}
