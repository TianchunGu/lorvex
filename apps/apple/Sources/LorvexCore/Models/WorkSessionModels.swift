import Foundation
import LorvexDomain

public struct LorvexWorkSession: Codable, Equatable, Sendable, Identifiable {
  public var record: TaskWorkSessionRecord
  public var taskTitle: String
  public var hasOverlap: Bool
  public var hasUnfinishedTaskMismatch: Bool
  public var id: String { record.id }
  public var requiresReview: Bool {
    record.needsReview || hasOverlap || hasUnfinishedTaskMismatch
  }
  public var start: Date { SyncTimestamp.parse(record.startedAt)?.date ?? .distantPast }
  public var end: Date? { record.endedAt.flatMap { SyncTimestamp.parse($0)?.date } }

  public func seconds(asOf now: Date) -> TimeInterval {
    max(0, (end ?? now).timeIntervalSince(start))
  }
}

public struct WorkSessionListTotal: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  public var name: String
  public var seconds: TimeInterval
  public var share: Double?
  public var sessions: [LorvexWorkSession]
}

public struct WorkSessionDaySummary: Codable, Equatable, Sendable {
  public var date: String
  public var totalSeconds: TimeInterval
  public var pendingReviewCount: Int
  public var lists: [WorkSessionListTotal]
  public var sessions: [LorvexWorkSession]
}
