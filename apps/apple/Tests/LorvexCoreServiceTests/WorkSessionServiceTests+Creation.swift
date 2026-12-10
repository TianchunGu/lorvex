import Foundation
import GRDB
import LorvexDomain
import XCTest

@testable import LorvexCore

extension WorkSessionServiceTests {
  func testCreateForEveryTaskStateKeepsTaskAndSnapshotsList() async throws {
    let now = instant("2026-12-11T00:00:00Z")
    let core = try SwiftLorvexCoreService.inMemory(wallClock: { now })
    let list = try await core.createList(name: "Research", description: nil)
    let base = instant("2026-12-09T15:50:00Z")
    _ = try await core.setPreference(key: "timezone", value: "\"Asia/Shanghai\"")
    for (index, state) in ["open", "in_progress", "completed", "cancelled", "someday", "archived"]
      .enumerated()
    {
      let task = try await core.createTask(title: state, notes: "")
      _ = try await core.moveTask(id: task.id, toListID: list.id)
      if state == "archived" {
        _ = try await core.archiveTask(id: task.id)
      } else if state != "open" {
        try transition(
          core, task.id, to: try XCTUnwrap(TaskStatus(rawValue: state)), at: "2026-12-10T12:00:00.000Z")
      }
      func taskRow() throws -> Row? {
        try core.read {
          try Row.fetchOne($0, sql: "SELECT * FROM tasks WHERE id = ?", arguments: [task.id])
        }
      }
      let before = try taskRow()
      let start = base.addingTimeInterval(Double(index) * 1800)
      let row = try await core.createWorkSession(
        taskID: task.id, startedAt: start, endedAt: start.addingTimeInterval(1800))
      XCTAssertEqual(try taskRow(), before)
      XCTAssertEqual(row.taskTitle, state)
      XCTAssertEqual(row.record.listId, list.id)
      XCTAssertEqual(row.record.listName, list.name)
      XCTAssertFalse(row.requiresReview)
      try core.read { db in
        XCTAssertEqual(
          try Int.fetchOne(
            db,
            sql: """
              SELECT COUNT(*) FROM ai_changelog WHERE operation = 'create_work_session'
              AND entity_id = ? AND before_json IS NULL AND json_extract(after_json, '$.id') = ?
              """, arguments: [row.id, row.id]), 1)
        XCTAssertEqual(
          try Int.fetchOne(
            db,
            sql: """
              SELECT COUNT(*) FROM sync_outbox WHERE entity_type = 'task_work_session' AND entity_id = ?
              """, arguments: [row.id]), 1)
      }
    }
    let choices = try await core.loadWorkSessionTaskChoices()
    XCTAssertEqual(
      Set(choices.map(\.title)),
      ["open", "in_progress", "completed", "cancelled", "someday", "archived"])
    let firstDay = try await core.loadWorkSessionSummary(date: "2026-12-09")
    XCTAssertEqual(firstDay.totalSeconds, 600)
    let nextDay = try await core.loadWorkSessionSummary(date: "2026-12-10")
    XCTAssertEqual(nextDay.totalSeconds, 6 * 1800 - 600 + 4 * 3600)
    XCTAssertEqual(nextDay.sessions.filter { $0.end != nil }.count, 6)
  }

  func testManualConflictsOnlyMarkPositiveIntersectionsAndRecover() async throws {
    let now = instant("2026-03-01T12:00:00Z")
    let core = try SwiftLorvexCoreService.inMemory(wallClock: { now })
    _ = try await core.setPreference(key: "timezone", value: "\"UTC\"")
    let task = try await core.createTask(title: "Historical task", notes: "")
    let other = try await core.createTask(title: "Other task", notes: "")
    let start = instant("2026-03-01T09:00:00Z")
    let boundary = start.addingTimeInterval(1800)
    func create(_ from: Date, _ to: Date, taskID: String, allow: Bool = false) async throws
      -> LorvexWorkSession
    {
      try await core.createWorkSession(
        taskID: taskID, startedAt: from, endedAt: to, allowOverlap: allow)
    }
    let first = try await create(start, boundary, taskID: task.id)
    let adjacent = try await create(boundary, boundary.addingTimeInterval(600), taskID: other.id)
    XCTAssertFalse(adjacent.requiresReview)
    try transition(core, other.id, to: .inProgress, at: "2026-03-01T11:00:00.000Z")
    let history = try await core.loadWorkSessions(taskID: other.id)
    let running = try XCTUnwrap(history.first(where: { $0.end == nil }))
    for (from, to, id, expectedField) in [
      (now, now, task.id, "ended_at"), (now, start, task.id, "ended_at"),
      (start, now.addingTimeInterval(1), task.id, "ended_at"),
      (start, boundary, "missing", "task_id"),
      (start.addingTimeInterval(60), now, task.id, "allow_overlap"),
    ] {
      do {
        _ = try await create(from, to, taskID: id)
        XCTFail("Invalid interval accepted")
      } catch LorvexCoreError.validation(let field, let message) {
        XCTAssertEqual(field, expectedField)
        if field == "allow_overlap" {
          for session in [first, adjacent, running] {
            XCTAssertTrue(message.contains(session.id) && message.contains(session.taskTitle))
            XCTAssertTrue(message.contains(session.record.startedAt))
          }
        }
      }
    }
    let conflict = try await create(start, boundary, taskID: other.id, allow: true)
    XCTAssertTrue(conflict.hasOverlap && conflict.requiresReview)
    XCTAssertFalse(conflict.record.needsReview)
    var summary = try await core.loadWorkSessionSummary(date: "2026-03-01")
    XCTAssertEqual(summary.pendingReviewCount, 2)
    XCTAssertEqual(summary.totalSeconds, 4200)
    _ = try await core.deleteWorkSession(id: conflict.id)
    summary = try await core.loadWorkSessionSummary(date: "2026-03-01")
    XCTAssertEqual(summary.pendingReviewCount, 0)
    XCTAssertEqual(summary.totalSeconds, 6000)
    // A zero-duration correction inside the proposed interval is never a conflict.
    _ = try await core.updateWorkSession(id: first.id, startedAt: start, endedAt: start)
    let restored = try await create(start.addingTimeInterval(-60), boundary, taskID: task.id)
    XCTAssertFalse(restored.requiresReview)
  }
}
