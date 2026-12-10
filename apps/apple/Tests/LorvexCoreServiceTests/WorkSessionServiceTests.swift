import Foundation
import GRDB
import LorvexDomain
import LorvexStore
import LorvexSync
import LorvexWorkflow
import XCTest

@testable import LorvexCore

final class WorkSessionServiceTests: XCTestCase {
  private let day = "2026-12-09"

  private func instant(_ time: String) -> Date {
    SyncTimestamp.parse(time)!.date
  }

  /// Exercise the production transition and write adapter with a deterministic
  /// instant; no runtime clock override or sleeping is needed.
  private func transition(
    _ core: SwiftLorvexCoreService, _ id: String,
    to status: TaskStatus, at time: String
  ) throws {
    try core.withWrite { db, hlc, device in
      let old = try String.fetchOne(
        db, sql: "SELECT status FROM tasks WHERE id = ?", arguments: [id])!
      let before = try TaskResponse.loadEnrichedTaskJSON(db, taskId: TaskId(trusted: id))
      let result = try LifecycleTransitions.applyLifecycleTransition(
        db, taskId: TaskId(trusted: id),
        oldStatus: TaskStatus(rawValue: old)!, newStatus: status,
        now: time, reminderVersion: hlc.nextVersionString())
      try core.flushLifecyclePlan(db, hlc: hlc, deviceId: device, plan: .from(transition: result))
      try core.enqueueUpsert(db, hlc: hlc, deviceId: device, kind: .task, entityId: id)
      try core.writeChangelogRow(
        db,
        SwiftLorvexCoreService.ChangelogEntry(
          operation: "test_transition", entityId: id,
          summary: "Task lifecycle", before: before,
          after: TaskResponse.loadEnrichedTaskJSON(db, taskId: TaskId(trusted: id))),
        deviceId: device)
    }
  }

  private func make() throws -> SwiftLorvexCoreService {
    try SwiftLorvexCoreService.inMemory()
  }

  private func task(_ core: SwiftLorvexCoreService, title: String = "Work") async throws
    -> LorvexTask
  {
    let task = try await core.createTask(title: title, notes: "")
    try await core.restoreImportedTaskMetadata(
      id: task.id, archivedAt: nil, deferCount: nil,
      lastDeferReason: nil, lastDeferredAt: nil, completedAt: nil,
      createdAt: "2026-12-01T00:00:00.000Z", updatedAt: nil)
    return task
  }

  private func count(_ core: SwiftLorvexCoreService, _ sql: String) throws -> Int {
    try core.read { try Int.fetchOne($0, sql: sql) ?? 0 }
  }

  func testTwoIntervalsAccumulateAndReopenKeepsHistory() async throws {
    let core = try make()
    let task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T01:25:00.000Z")
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T02:00:00.000Z")
    try transition(core, task.id, to: .completed, at: "2026-12-09T02:35:00.000Z")
    let sessions = try await core.loadWorkSessions(taskID: task.id)
    XCTAssertEqual(sessions.count, 2)
    XCTAssertEqual(sessions.reduce(0) { $0 + $1.seconds(asOf: Date()) }, 3600)
    XCTAssertTrue(sessions.allSatisfy { !$0.requiresReview && $0.end != nil })
    _ = try await core.reopenTaskReturningTask(id: task.id)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions"), 2)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM local_work_session_changes"), 0)
    XCTAssertGreaterThan(
      try count(core, "SELECT COUNT(*) FROM ai_changelog WHERE entity_type = 'task_work_session'"),
      0)
    XCTAssertGreaterThan(
      try count(core, "SELECT COUNT(*) FROM sync_outbox WHERE entity_type = 'task_work_session'"), 0
    )
  }

  func testSwitchClosesPreviousAtExactlyTheSameInstant() async throws {
    let core = try make()
    let a = try await task(core, title: "A")
    let b = try await task(core, title: "B")
    try transition(core, a.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, b.id, to: .inProgress, at: "2026-12-09T01:25:00.000Z")
    let sessions = try await core.loadWorkSessions(taskID: nil)
    XCTAssertEqual(
      sessions.first { $0.record.taskId == a.id }?.record.endedAt,
      sessions.first { $0.record.taskId == b.id }?.record.startedAt)
    let previous = try await core.loadTask(id: a.id)
    XCTAssertEqual(previous.status, .open)
    XCTAssertTrue(sessions.allSatisfy { !$0.hasOverlap })
  }

  func testBlockedStartRollsBackAndRepeatedOperationsDoNotDuplicate() async throws {
    let core = try make()
    let a = try await task(core)
    let prerequisite = try await task(core)
    let b = try await core.createTask(
      TaskCreateDraft(title: "Blocked", dependsOn: [prerequisite.id]))
    _ = try await core.startTaskReturningTask(id: a.id)
    let before = try await core.loadWorkSessions(taskID: nil)
    do {
      _ = try await core.startTaskReturningTask(id: b.id)
      XCTFail("Dependency must block start")
    } catch {}
    let after = try await core.loadWorkSessions(taskID: nil)
    XCTAssertEqual(before.map(\.record), after.map(\.record))
    _ = try await core.startTaskReturningTask(id: a.id)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions"), 1)
    _ = try await core.pauseTaskReturningTask(id: a.id)
    _ = try await core.pauseTaskReturningTask(id: a.id)
    _ = try await core.completeTaskReturningTask(id: a.id)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions"), 1)
  }

  func testMidnightUsesConfiguredTimezone() async throws {
    let core = try make()
    let task = try await task(core)
    _ = try await core.setPreference(key: "timezone", value: "\"Asia/Shanghai\"")
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T15:50:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T16:20:00.000Z")
    let first = try await core.loadWorkSessionSummary(date: day)
    let second = try await core.loadWorkSessionSummary(date: "2026-12-10")
    XCTAssertEqual(first.totalSeconds, 600)
    XCTAssertEqual(second.totalSeconds, 1200)
  }

  func testListSharesIncludeIncompleteTasksAndPreserveOriginalList() async throws {
    let core = try make()
    let a = try await task(core)
    let b = try await task(core)
    let one = try await core.createList(name: "Research", description: nil)
    let two = try await core.createList(name: "Study", description: nil)
    _ = try await core.moveTask(id: a.id, toListID: one.id)
    _ = try await core.moveTask(id: b.id, toListID: two.id)
    try transition(core, a.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, b.id, to: .inProgress, at: "2026-12-09T02:00:00.000Z")
    try transition(core, b.id, to: .open, at: "2026-12-09T02:30:00.000Z")
    _ = try await core.moveTask(id: a.id, toListID: two.id)
    let summary = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(summary.totalSeconds, 5400)
    XCTAssertEqual(summary.lists.first { $0.id == one.id }?.seconds, 3600)
    XCTAssertEqual(summary.lists.first { $0.id == one.id }?.share ?? 0, 2.0 / 3, accuracy: 0.00001)
    XCTAssertEqual(summary.lists.first { $0.id == two.id }?.share ?? 0, 1.0 / 3, accuracy: 0.00001)
  }

  func testCorrectionAndDeletionUpdateSummaryAndTombstone() async throws {
    let core = try make()
    let task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T02:00:00.000Z")
    let original = try await core.loadWorkSessions(taskID: task.id).first!
    _ = try await core.updateWorkSession(
      id: original.id, startedAt: original.start,
      endedAt: instant("2026-12-09T01:30:00.000Z"))
    let corrected = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(corrected.totalSeconds, 1800)
    _ = try await core.deleteWorkSession(id: original.id)
    let removed = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(removed.totalSeconds, 0)
    XCTAssertEqual(
      try count(
        core, "SELECT COUNT(*) FROM sync_tombstones WHERE entity_type = 'task_work_session'"), 1)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM local_work_session_changes"), 0)
  }

  func testInterruptedOpenIntervalNeedsConfirmation() async throws {
    let core = try make()
    let task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    let recovery = try await core.interruptWorkSessions(
      at: instant("2026-12-09T02:00:00.000Z"), requiresReview: true)
    XCTAssertEqual(recovery.count, 1)
    XCTAssertTrue(recovery[0].requiresReview)
    let pending = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(pending.totalSeconds, 0)
    XCTAssertEqual(pending.pendingReviewCount, 1)
    _ = try await core.updateWorkSession(
      id: recovery[0].id, startedAt: recovery[0].start,
      endedAt: instant("2026-12-09T01:25:00.000Z"))
    let confirmed = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(confirmed.totalSeconds, 1500)
  }

  func testDelayedSleepTrimsOldIntervalWithoutPausingNewWork() async throws {
    let core = try make()
    let a = try await task(core)
    let b = try await task(core)
    try transition(core, a.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, b.id, to: .inProgress, at: "2026-12-09T02:00:00.000Z")
    _ = try await core.interruptWorkSessions(
      at: instant("2026-12-09T01:30:00.000Z"), requiresReview: false)
    let old = try await core.loadWorkSessions(taskID: a.id).first!
    XCTAssertEqual(old.record.endedAt, "2026-12-09T01:30:00.000Z")
    let current = try await core.loadTask(id: b.id)
    XCTAssertEqual(current.status, .inProgress)
    let new = try await core.loadWorkSessions(taskID: b.id).first!
    XCTAssertNil(new.record.endedAt)
  }

  func testOverlappingRemoteIntervalsAreRetainedAndExcludedUntilCorrected() async throws {
    let core = try make()
    let a = try await task(core)
    let b = try await task(core)
    try transition(core, a.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, a.id, to: .open, at: "2026-12-09T02:00:00.000Z")
    var remote = try await core.loadWorkSessions(taskID: a.id).first!.record
    remote.id = EntityID.newEntityIDString()
    remote.taskId = b.id
    remote.startedAt = "2026-12-09T01:30:00.000Z"
    remote.endedAt = "2026-12-09T02:30:00.000Z"
    _ = try await core.importWorkSessionBackup(.init(records: [remote]))
    let conflict = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(conflict.sessions.count, 2)
    XCTAssertEqual(conflict.pendingReviewCount, 2)
    XCTAssertEqual(conflict.totalSeconds, 0)
    _ = try await core.updateWorkSession(
      id: remote.id,
      startedAt: instant("2026-12-09T02:00:00.000Z"), endedAt: instant("2026-12-09T02:30:00.000Z"))
    let resolved = try await core.loadWorkSessionSummary(date: day)
    XCTAssertEqual(resolved.pendingReviewCount, 0)
    XCTAssertEqual(resolved.totalSeconds, 5400)
  }

  func testVersionTwoJSONAndZipRoundTripAndRejectUnknownInventory() async throws {
    let core = try make()
    let task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T01:25:00.000Z")
    let snapshot = try await core.loadSnapshotForDataExport(
      entities: ["all"], includeNativeTaskGraph: true)
    let payload = snapshot.payload
    let json = try LorvexDataExporter.render(payload: payload, format: .json)
    let restored = try LorvexDataImporter.decodeFull(Data(json.utf8))
    XCTAssertEqual(restored.payload.workSessionBackup, payload.workSessionBackup)
    let zip = try LorvexDataExporter.renderZip(payload: payload, generatedAt: nil, appVersion: nil)
    let fromZip = try LorvexDataImporter.decodeFull(zip)
    XCTAssertEqual(fromZip.payload.workSessionBackup, payload.workSessionBackup)
    var object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    var history = object["workSessions"] as! [String: Any]
    history["unrecognized"] = true
    object["workSessions"] = history
    XCTAssertThrowsError(
      try LorvexDataImporter.decodeFull(JSONSerialization.data(withJSONObject: object)))
    let destination = try make()
    _ = await LorvexDataImporter.apply(
      plan: LorvexDataImporter.plan(for: restored.payload), decoded: restored, using: destination)
    let actual = try await destination.loadWorkSessionSummary(date: day)
    XCTAssertEqual(actual.totalSeconds, 1500)
    _ = await LorvexDataImporter.apply(
      plan: LorvexDataImporter.plan(for: restored.payload), decoded: restored, using: destination)
    XCTAssertEqual(try count(destination, "SELECT COUNT(*) FROM task_work_sessions"), 1)
  }
  func testLegacyInProgressTaskStartsRecordingOnlyAfterExplicitStart() async throws {
    let core = try make(), task = try await task(core)
    try await core.restoreImportedTaskLifecycleState(id: task.id, status: .inProgress)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions"), 0)
    _ = try await core.startTaskReturningTask(id: task.id)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions WHERE ended_at IS NULL"), 1)
    _ = try await core.cancelTaskReturningTask(id: task.id)
    let records = try await core.loadWorkSessions(taskID: task.id)
    XCTAssertNotNil(records.first?.record.endedAt)
  }

  func testInboundReplayDeleteAndFullResyncKeepTheSameIntervalIdentity() async throws {
    let source = try make(), peer = try make(), task = try await task(source)
    try transition(source, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(source, task.id, to: .open, at: "2026-12-09T01:25:00.000Z")
    let outgoing = try source.pendingOutbound().map(\.envelope)
    _ = try peer.applyInbound(outgoing, undecodable: 0)
    _ = try peer.applyInbound(outgoing, undecodable: 0)
    let interval = try await peer.loadWorkSessions(taskID: task.id).first!
    XCTAssertEqual(interval.seconds(asOf: Date()), 1500)
    XCTAssertEqual(try count(peer, "SELECT COUNT(*) FROM task_work_sessions"), 1)
    try source.write { db in
      try db.execute(sql: "DELETE FROM sync_outbox")
      let report = try Outbox.enqueueAllLiveForFullResync(db)
      XCTAssertEqual(report.skipped, 0)
    }
    XCTAssertTrue(try source.pendingOutbound().contains { $0.envelope.entityType == .taskWorkSession })
    _ = try await source.deleteWorkSession(id: interval.id)
    _ = try peer.applyInbound(source.pendingOutbound().map(\.envelope), undecodable: 0)
    XCTAssertEqual(try count(peer, "SELECT COUNT(*) FROM task_work_sessions"), 0)
    _ = try peer.applyInbound(outgoing, undecodable: 0)
    XCTAssertEqual(try count(peer, "SELECT COUNT(*) FROM task_work_sessions"), 0, "Tombstone prevents resurrection")
  }

  func testParentPermanentDeletionCascadesWorkHistoryAndSyncedDeath() async throws {
    let core = try make(), task = try await task(core)
    _ = try await core.startTaskReturningTask(id: task.id)
    _ = try await core.archiveTask(id: task.id)
    let closed = try await core.loadWorkSessions(taskID: task.id)
    XCTAssertTrue(closed.allSatisfy { $0.end != nil && !$0.requiresReview })
    try await core.deleteTask(id: task.id)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM task_work_sessions"), 0)
    XCTAssertEqual(try count(core, "SELECT COUNT(*) FROM sync_tombstones WHERE entity_type = 'task_work_session'"), 1)
  }

  func testOpenBackupRestorePreservesUnknownFieldsAndDoesNotReopenOnReplay() async throws {
    let core = try make(), task = try await task(core)
    _ = try await core.startTaskReturningTask(id: task.id)
    let record = try await core.loadWorkSessions(taskID: task.id).first!.record
    let peer = try make()
    // Restore the task roots before the independent history document.
    _ = try peer.applyInbound(core.pendingOutbound().map(\.envelope).filter { $0.entityType != .taskWorkSession }, undecodable: 0)
    guard case .object(var object) = record.jsonValue else { return XCTFail("Object required") }
    object["future_field"] = .string("preserved")
    let shadow = NativeTaskPayloadShadowSnapshot(entityType: .taskWorkSession, entityID: record.id,
      baseVersion: try Hlc.parseCanonical(record.version), payloadSchemaVersion: 7,
      rawPayloadJSON: try canonicalizeJSON(.object(object)), sourceDeviceID: "archive-device",
      updatedAt: record.updatedAt)
    let history = WorkSessionBackup(records: [record], payloadShadows: [shadow])
    _ = try await peer.importWorkSessionBackup(history)
    let pending = try await peer.loadWorkSessions(taskID: task.id).first!
    XCTAssertTrue(pending.requiresReview)
    _ = try await peer.updateWorkSession(id: pending.id, startedAt: instant("2026-12-09T01:00:00.000Z"),
      endedAt: instant("2026-12-09T01:25:00.000Z"))
    let corrected = try await peer.loadWorkSessions(taskID: task.id).first!.record
    _ = try await peer.importWorkSessionBackup(history)
    let replay = try await peer.loadWorkSessions(taskID: task.id).first!.record
    XCTAssertEqual(replay, corrected)
    let exported = try await peer.loadSnapshotForDataExport(entities: ["all"], includeNativeTaskGraph: true)
    XCTAssertEqual(exported.payload.workSessionBackup?.payloadShadows.count, 1)
    XCTAssertTrue(exported.payload.workSessionBackup?.payloadShadows.first?.rawPayloadJSON.contains("future_field") == true)
    var olderArchive = exported.payload.workSessionBackup!
    olderArchive.payloadShadows[0].payloadSchemaVersion = 6
    olderArchive.payloadShadows[0].rawPayloadJSON = "{}"
    _ = try await peer.importWorkSessionBackup(olderArchive)
    let retained = try await peer.loadSnapshotForDataExport(entities: ["all"], includeNativeTaskGraph: true)
    XCTAssertEqual(retained.payload.workSessionBackup?.payloadShadows,
      exported.payload.workSessionBackup?.payloadShadows, "Same-clock restore must not downgrade newer fields")

  }

  func testFileBackedStoreKeepsIntervalsAcrossReopen() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let path = directory.appendingPathComponent("work.sqlite").path
    let core = SwiftLorvexCoreService(databasePath: path)
    let task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T01:25:00.000Z")
    core.closeStoreForCutover()
    let reopened = SwiftLorvexCoreService(databasePath: path)
    let sessions = try await reopened.loadWorkSessions(taskID: task.id)
    XCTAssertEqual(sessions.count, 1)
    XCTAssertEqual(sessions[0].seconds(asOf: Date()), 1500)
    reopened.closeStoreForCutover()
  }

  func testUnscheduledWorkIsClippedIntoCalendarDays() async throws {
    let core = try make(), task = try await task(core)
    XCTAssertNil(task.plannedDate)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T15:50:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T16:20:00.000Z")
    let sessions = try await core.loadWorkSessions(taskID: task.id)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
    let first = WorkSessionCalendarLayout.blocks(on: instant("2026-12-09T00:00:00.000Z"),
      calendar: calendar, sessions: sessions, now: Date())
    let next = WorkSessionCalendarLayout.blocks(on: instant("2026-12-10T00:00:00.000Z"),
      calendar: calendar, sessions: sessions, now: Date())
    XCTAssertEqual(first.count, 1); XCTAssertEqual(next.count, 1)
    XCTAssertEqual(first[0].startMinute, 1430); XCTAssertEqual(first[0].endMinute, 1440)
    XCTAssertEqual(first[0].seconds, 600)
    XCTAssertEqual(next[0].startMinute, 0); XCTAssertEqual(next[0].endMinute, 20)
    XCTAssertEqual(next[0].seconds, 1200)
  }

  func testSummaryRespectsTwentyThreeAndTwentyFiveHourDSTDays() async throws {
    let core = try make(), task = try await task(core)
    _ = try await core.setPreference(key: "timezone", value: "\"America/New_York\"")
    try transition(core, task.id, to: .inProgress, at: "2026-03-08T05:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-03-09T04:00:00.000Z")
    try transition(core, task.id, to: .inProgress, at: "2026-11-01T04:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-11-02T05:00:00.000Z")
    let spring = try await core.loadWorkSessionSummary(date: "2026-03-08")
    let fall = try await core.loadWorkSessionSummary(date: "2026-11-01")
    XCTAssertEqual(spring.totalSeconds, 23 * 3600)
    XCTAssertEqual(fall.totalSeconds, 25 * 3600)
  }

  func testInvalidHistoryIsRejectedBeforeAnyCategoryWrites() async throws {
    let core = try make(), task = try await task(core)
    try transition(core, task.id, to: .inProgress, at: "2026-12-09T01:00:00.000Z")
    try transition(core, task.id, to: .open, at: "2026-12-09T01:25:00.000Z")
    var payload = try await core.loadSnapshotForDataExport(entities: ["all"], includeNativeTaskGraph: true).payload
    payload.workSessionBackup!.records[0].taskId = EntityID.newEntityIDString()
    let destination = try make()
    let summary = await LorvexDataImporter.apply(plan: LorvexDataImporter.plan(for: payload),
      payload: payload, using: destination)
    XCTAssertNotNil(summary.rejection)
    XCTAssertEqual(try count(destination, "SELECT COUNT(*) FROM tasks"), 0)
    XCTAssertEqual(try count(destination, "SELECT COUNT(*) FROM lists"), 1)
    XCTAssertEqual(try count(destination, "SELECT COUNT(*) FROM task_work_sessions"), 0)
  }

}
