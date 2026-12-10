import Foundation
import GRDB
import LorvexDomain
import LorvexStore
import LorvexWorkflow

extension SwiftLorvexCoreService {
  public func loadWorkSessions(taskID: String?) async throws -> [LorvexWorkSession] {
    try read { db in
      let all = try Self.workSessions(db, now: wallClock())
      return taskID.map { id in all.filter { $0.record.taskId == id } } ?? all
    }
  }

  public func loadWorkSessionSummary(date: String) async throws -> WorkSessionDaySummary {
    try read { db in try Self.workSessionSummary(db, date: date, now: wallClock()) }
  }

  static func workSessions(_ db: Database, now: Date) throws -> [LorvexWorkSession] {
    let records = try TaskWorkSessionRepo.all(db)
    let tasks = try Row.fetchAll(db, sql: "SELECT id, title, status, archived_at FROM tasks")
    let byId = Dictionary(uniqueKeysWithValues: tasks.map { ($0["id"] as String, $0) })
    var result: [LorvexWorkSession] = []
    for record in records {
      _ = try record.validated()
      guard let task = byId[record.taskId] else {
        throw LorvexCoreError.validation(field: "work_session", message: "Missing parent task")
      }
      let mismatch =
        record.endedAt == nil
        && ((task["status"] as String) != StatusName.inProgress
          || (task["archived_at"] as String?) != nil)
      let clockIssue =
        (SyncTimestamp.parse(record.startedAt)?.date ?? .distantFuture) > now
        || record.endedAt.flatMap { SyncTimestamp.parse($0)?.date }.map { $0 > now } == true
      result.append(
        LorvexWorkSession(
          record: record, taskTitle: task["title"], hasOverlap: false,
          hasUnfinishedTaskMismatch: mismatch || clockIssue))
    }
    // A connected group of overlapping half-open intervals marks every affected
    // record. Pending records remain visible but contribute no invented time.
    var group: [Int] = []
    var groupEnd = Date.distantPast
    for index in result.indices {
      let start = result[index].start
      let end = result[index].end ?? now
      guard end > start else { continue }
      if start >= groupEnd {
        group = [index]
        groupEnd = end
      } else {
        group.append(index)
        groupEnd = max(groupEnd, end)
        if group.count == 2 { result[group[0]].hasOverlap = true }
        result[index].hasOverlap = true
      }
    }
    return result
  }

  static func workSessionSummary(
    _ db: Database, date: String, now: Date
  ) throws -> WorkSessionDaySummary {
    let bounds = try WorkflowTimezone.dayWindowUtcBoundsForConn(db, endingOn: date, spanDays: 1)
    guard let dayStart = SyncTimestamp.parse(bounds.startUtc)?.date,
      let dayEnd = SyncTimestamp.parse(bounds.endUtc)?.date
    else { throw LorvexCoreError.validation(field: "date", message: "Invalid day bounds") }
    let sessions = try workSessions(db, now: now).filter {
      $0.start < dayEnd && ($0.end ?? now) > dayStart
    }
    func seconds(_ session: LorvexWorkSession) -> TimeInterval {
      session.requiresReview
        ? 0
        : max(0, min(session.end ?? now, dayEnd).timeIntervalSince(max(session.start, dayStart)))
    }
    let total = sessions.reduce(0) { $0 + seconds($1) }
    let groups = Dictionary(grouping: sessions, by: { $0.record.listId })
    var lists: [WorkSessionListTotal] = []
    for (id, values) in groups {
      let duration: TimeInterval = values.reduce(0) { $0 + seconds($1) }
      let share: Double? = total > 0 ? duration / total : nil
      lists.append(
        WorkSessionListTotal(
          id: id, name: values.last?.record.listName ?? "", seconds: duration,
          share: share, sessions: values))
    }
    lists.sort { left, right in
      left.seconds == right.seconds ? left.id < right.id : left.seconds > right.seconds
    }
    return WorkSessionDaySummary(
      date: date, totalSeconds: total, pendingReviewCount: sessions.filter(\.requiresReview).count,
      lists: lists, sessions: sessions)
  }
}
