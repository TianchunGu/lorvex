import Foundation
import LorvexCore
import Testing

@testable import LorvexApple

private func row(_ id: String, _ priority: LorvexTask.Priority, _ status: LorvexTask.Status = .open) -> LorvexTask {
  LorvexTask(id: id, title: id, notes: "", priority: priority, status: status, dueDate: nil,
    plannedDate: nil, plannedTime: nil, estimatedMinutes: nil, tags: [])
}

@Test
func queueKeepsSourceOrderAndShowsEmptyDropTargetsOnlyInAnUnfilteredWorkspace() {
  let day = "2026-01-02"
  var first = row("z", .p1)
  first.dueDate = LorvexDateFormatters.ymdUTC.date(from: "2026-01-01")
  var second = row("a", .p1)
  second.dueDate = LorvexDateFormatters.ymdUTC.date(from: day)
  let rows = [first, second, row("low", .p3)]
  let groups = TaskPriorityGroup.queue(rows, keepEmpty: true, hasMore: true, logicalDay: day)
  #expect(groups.map(\.id) == ["p1", "p2", "p3"])
  #expect(groups.map(\.overdue) == [1, 0, 0])
  #expect(groups.map(\.countText) == [2.formatted(), 0.formatted() + "+", 1.formatted() + "+"])
  #expect(TaskPriorityGroup.visibleIDs(in: groups, later: [row("later", .p2)], history: [row("done", .p2)]) {
    $0.priority != .p3
  } == ["z", "a", "later", "done"])
  let filtered = TaskPriorityGroup.queue(rows, keepEmpty: false, hasMore: false, logicalDay: day)
  #expect(filtered.map(\.id) == ["p1", "p3"])
  #expect(filtered.allSatisfy { !$0.hasMore })
  #expect(TaskPriorityGroup.queue([], keepEmpty: false, hasMore: false, logicalDay: day).isEmpty)
}

@Test
func pendingPagesMarkUnloadedPriorityCountsAsPartial() {
  let day = "2026-01-02"
  for last in LorvexTask.Priority.allCases {
    let groups = TaskPriorityGroup.queue([row("last", last)], keepEmpty: true, hasMore: true, logicalDay: day)
    #expect(groups.filter(\.hasMore).map(\.priority)
      == LorvexTask.Priority.allCases.filter { $0 >= last || $0 == .p2 })
  }
  let empty = TaskPriorityGroup.queue([], keepEmpty: true, hasMore: true, logicalDay: day)
  #expect(empty.map(\.countText) == Array(repeating: 0.formatted() + "+", count: 3))
  let finished = TaskPriorityGroup.queue([], keepEmpty: true, hasMore: false, logicalDay: day)
  #expect(finished.allSatisfy { !$0.hasMore })
}

@Test
func auditSortsWithinPriorityAcrossWorkingStatesAndCollectsResolvedRows() {
  let day = "2026-01-02"
  let future = LorvexDateFormatters.ymdUTC.date(from: "2026-01-10")
  var deferred = row("b", .p1)
  deferred.plannedDate = future
  var hidden = row("a", .p1)
  hidden.availableFrom = future
  let rows = [row("x", .p2, .someday), row("y", .p1, .inProgress), deferred, hidden,
    row("d", .p3, .completed), row("c", .p1, .cancelled)]
  let groups = TaskPriorityGroup.audit(rows, sortOrder: [KeyPathComparator(\.title)], logicalDay: day)
  #expect(groups.map(\.id) == ["p1", "p2", "closed"])
  #expect(TaskPriorityGroup.visibleIDs(in: groups, later: [], history: []) { $0.priority != nil }
    == ["a", "b", "y", "x"])
  let reversed = TaskPriorityGroup.audit(rows, sortOrder: [KeyPathComparator(\.title, order: .reverse)], logicalDay: day)
  #expect(TaskPriorityGroup.visibleIDs(in: reversed, later: [], history: []) { $0.priority != .p2 }
    == ["y", "b", "a", "d", "c"])
}

@MainActor
@Test
func priorityDropSkipsUnchangedTasksAndUndoesAndRedoesTheBatch() async throws {
  let core = try await makeSeededInMemoryCore()
  let store = AppStore(core: core)
  let high = try await core.createTask(TaskCreateDraft(title: "High", priority: .p1))
  let low = try await core.createTask(TaskCreateDraft(title: "Low", priority: .p3))
  let normal = try await core.createTask(TaskCreateDraft(title: "Unset"))
  _ = try await core.updateTask(TaskUpdateDraft(id: normal.id, clearsPriority: true))
  let manager = UndoManager()
  manager.groupsByEvent = false
  await store.changeTaskPriority([normal.id], to: .p2, undoManager: manager)
  #expect(!manager.canUndo)
  manager.beginUndoGrouping()
  await store.changeTaskPriority([high.id, low.id, normal.id, low.id], to: .p1, undoManager: manager)
  manager.endUndoGrouping()
  #expect(try await core.loadTask(id: normal.id).priority == .p1)
  #expect(try await core.loadTask(id: low.id).priority == .p1)

  manager.undo()
  try await waitForPriority(.p3, id: low.id, core: core)
  #expect(try await core.loadTask(id: normal.id).priority == .p2)
  #expect(try await core.loadTask(id: high.id).priority == .p1)
  // The storage value of the legacy task must still be NULL after undo.
  let original = try await core.applyTaskPriorities([TaskPriorityAssignment(id: normal.id, priority: .p3)])
  #expect(original == [TaskPriorityAssignment(id: normal.id, priority: nil)])
  _ = try await core.applyTaskPriorities(original)
  #expect(manager.canRedo)
  manager.redo()
  try await waitForPriority(.p1, id: low.id, core: core)
  #expect(try await core.loadTask(id: normal.id).priority == .p1)
  #expect(store.errorMessage == nil)
}

private func waitForPriority(_ priority: LorvexTask.Priority, id: String, core: any LorvexCoreServicing) async throws {
  for _ in 0..<100 {
    if try await core.loadTask(id: id).priority == priority { return }
    try await Task.sleep(for: .milliseconds(30))
  }
  Issue.record("Timed out waiting for priority \(priority)")
}
