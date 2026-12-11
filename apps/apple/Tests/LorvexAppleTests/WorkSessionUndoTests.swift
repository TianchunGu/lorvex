import Foundation
import LorvexCore
import LorvexDomain
import Testing

@testable import LorvexApple

@Suite("Work interval canonical undo")
@MainActor
struct WorkSessionUndoTests {
  private func make() async throws -> (AppStore, LorvexTask, DateInterval) {
    let core = try SwiftLorvexCoreService.inMemory()
    let task = try await core.createTask(title: "Recorded work", notes: "")
    let start = SyncTimestamp.parse("2025-03-12T09:00:00Z")!.date
    return (AppStore(core: core), task, DateInterval(start: start, duration: 1800))
  }

  private func wait(_ condition: () async throws -> Bool) async throws {
    for _ in 0..<600 {
      if try await condition() { return }
      try await Task.sleep(for: .milliseconds(50))
    }
    Issue.record("Canonical undo did not finish")
  }

  @Test("Create undo deletes and redo creates exactly one interval; rapid redo/undo serializes")
  func creation() async throws {
    let (store, task, interval) = try await make()
    let manager = UndoManager()
    manager.groupsByEvent = false
    _ = try await store.createRecordedWork(taskID: task.id, interval: interval, allowOverlap: false, undoManager: manager)
    #expect(manager.canUndo)
    manager.undo()
    try await wait { try await store.core.loadWorkSessions(taskID: task.id).isEmpty }
    #expect(manager.canRedo)
    manager.redo()
    try await wait { try await store.core.loadWorkSessions(taskID: task.id).count == 1 }
    manager.undo()
    manager.redo()
    manager.undo()
    try await wait { try await store.core.loadWorkSessions(taskID: task.id).isEmpty }
    manager.redo()
    try await wait {
      let rows = try await store.core.loadWorkSessions(taskID: task.id)
      return rows.count == 1 && rows.first?.start == interval.start && rows.first?.end == interval.end
    }
    #expect(store.errorMessage == nil)
  }

  @Test("Move and resize write canonically, undo restores the prior endpoints")
  func adjustments() async throws {
    let (store, task, interval) = try await make()
    let row = try await store.createRecordedWork(taskID: task.id, interval: interval, allowOverlap: false, undoManager: nil)
    let manager = UndoManager()
    manager.groupsByEvent = false
    let moved = DateInterval(start: interval.start.addingTimeInterval(3600), duration: 2700)
    _ = try await store.adjustRecordedWork(id: row.id, interval: moved, undoManager: manager)
    manager.undo()
    try await wait {
      let rows = try await store.core.loadWorkSessions(taskID: task.id)
      return rows.first?.start == interval.start && rows.first?.end == interval.end
    }
    manager.redo()
    try await wait {
      let rows = try await store.core.loadWorkSessions(taskID: task.id)
      return rows.first?.start == moved.start && rows.first?.end == moved.end
    }
  }

  @Test("Redo of create followed by adjust uses the recreated canonical id")
  func combinedHistory() async throws {
    let (store, task, interval) = try await make()
    let manager = UndoManager()
    manager.groupsByEvent = false
    let row = try await store.createRecordedWork(taskID: task.id, interval: interval,
      allowOverlap: false, undoManager: manager)
    let moved = DateInterval(start: interval.end, duration: 2700)
    _ = try await store.adjustRecordedWork(id: row.id, interval: moved, undoManager: manager)
    manager.undo()
    manager.undo()
    await store.workSessionUndo.pending?.value
    #expect(try await store.core.loadWorkSessions(taskID: task.id).isEmpty)
    manager.redo()
    manager.redo()
    await store.workSessionUndo.pending?.value
    let restored = try #require(await store.core.loadWorkSessions(taskID: task.id).first)
    #expect(restored.id != row.id)
    #expect(restored.start == moved.start)
    #expect(restored.end == moved.end)
    #expect(store.errorMessage == nil)
  }

  @Test("A running interval refuses drag mutation and remains running")
  func runningGuard() async throws {
    let (store, task, interval) = try await make()
    _ = try await store.core.startTask(id: task.id)
    let row = try #require(await store.core.loadWorkSessions(taskID: task.id).first)
    #expect(row.end == nil)
    let result = try await store.adjustRecordedWork(id: row.id, interval: interval, undoManager: nil)
    #expect(result == nil)
    #expect(try await store.core.loadWorkSessions(taskID: task.id).first?.end == nil)
  }

  @Test("Confirming unchanged interrupted times clears their review flag")
  func confirmReviewWithoutChangingTimes() async throws {
    let (store, task, _) = try await make()
    _ = try await store.core.startTask(id: task.id)
    _ = try await store.core.interruptWorkSessions(at: Date(), requiresReview: true)
    let row = try #require(await store.core.loadWorkSessions(taskID: task.id).first)
    let end = try #require(row.end)
    #expect(row.record.needsReview)
    _ = try await store.adjustRecordedWork(id: row.id,
      interval: DateInterval(start: row.start, end: max(row.start, end)), confirmingReview: true, undoManager: nil)
    let confirmed = try #require(await store.core.loadWorkSessions(taskID: task.id).first)
    #expect(!confirmed.record.needsReview)
  }

  @Test("Overlapping task drops require confirmation and touching edges remain conflict free")
  func conflictRouting() async throws {
    let (store, task, interval) = try await make()
    _ = try await store.createRecordedWork(taskID: task.id, interval: interval, allowOverlap: false, undoManager: nil)
    do {
      _ = try await store.createRecordedWork(taskID: task.id, interval: interval, allowOverlap: false, undoManager: nil)
      Issue.record("An overlapping drop should request explicit confirmation")
    } catch LorvexCoreError.validation(field: "allow_overlap", message: _) {}
    #expect(try await store.core.loadWorkSessions(taskID: task.id).count == 1)
    let adjacent = DateInterval(start: interval.end, duration: 1800)
    _ = try await store.createRecordedWork(taskID: task.id, interval: adjacent, allowOverlap: false, undoManager: nil)
    #expect(try await store.core.loadWorkSessions(taskID: task.id).allSatisfy { !$0.hasOverlap })
  }
}
