import Foundation
import LorvexCore

extension AppStore {
  func createRecordedWork(
    taskID: String, interval: DateInterval, allowOverlap: Bool, undoManager: UndoManager?
  ) async throws -> LorvexWorkSession {
    let session = try await core.createWorkSession(taskID: taskID,
      startedAt: interval.start, endedAt: interval.end, allowOverlap: allowOverlap)
    WorkSessionUndoAction(store: self, session: session).register(
      undo: nil, redo: interval, manager: undoManager, name: WorkSessionCopy.add)
    return session
  }

  /// Read the current record before a drag writes: a stale rendered block must not stop a timer.
  func adjustRecordedWork(
    id: String, interval: DateInterval, confirmingReview: Bool = false, undoManager: UndoManager?
  ) async throws -> LorvexWorkSession? {
    guard let original = try await core.loadWorkSessions(taskID: nil).first(where: { $0.id == id }),
      let end = original.end else { return nil }
    let old = DateInterval(start: original.start, end: max(original.start, end))
    guard old != interval || confirmingReview else { return original }
    let result = try await core.updateWorkSession(id: id, startedAt: interval.start, endedAt: interval.end)
    if old != interval {
      WorkSessionUndoAction(store: self, session: result).register(
        undo: old, redo: interval, manager: undoManager, name: WorkSessionCopy.edit)
    }
    return result
  }

  func reconcileRecordedWork() async {
    await reconcileAfterCommittedMutation(source: "work.session.interval") {
      try await afterSelectedTaskMutation()
    }
  }
}

/// Redo of a deleted interval receives a new canonical id. One serialized chain owns that id,
/// so rapid undo/redo cannot update a deleted row or duplicate a restored interval.
@MainActor
final class WorkSessionUndoAction {
  private weak var store: AppStore?
  private let taskID: String
  private let identity: WorkSessionUndoState.Identity

  init(store: AppStore, session: LorvexWorkSession) {
    self.store = store
    taskID = session.record.taskId
    identity = store.workSessionUndo.identity(for: session.id)
  }

  func register(undo: DateInterval?, redo: DateInterval?, manager: UndoManager?, name: String) {
    guard let manager else { return }
    let needsGroup = manager.groupingLevel == 0
    if needsGroup { manager.beginUndoGrouping() }
    manager.registerUndo(withTarget: self) { [self, weak manager] _ in
      MainActor.assumeIsolated {
        register(undo: redo, redo: undo, manager: manager, name: name)
        guard let store else { return }
        let previous = store.workSessionUndo.pending
        store.workSessionUndo.pending = Task { @MainActor in
          await previous?.value
          await apply(undo)
        }
      }
    }
    manager.setActionName(name)
    if needsGroup { manager.endUndoGrouping() }
  }

  private func apply(_ interval: DateInterval?) async {
    guard let store else { return }
    let result = await store.performCanonicalMutation {
      if let interval {
        if let id = self.identity.id {
          _ = try await store.core.updateWorkSession(id: id,
            startedAt: interval.start, endedAt: interval.end)
        } else {
          let row = try await store.core.createWorkSession(taskID: self.taskID,
            startedAt: interval.start, endedAt: interval.end, allowOverlap: true)
          self.identity.id = row.id
        }
      } else if let id = self.identity.id {
        _ = try await store.core.deleteWorkSession(id: id)
        self.identity.id = nil
      }
      return true
    }
    if result == true { await store.reconcileRecordedWork() }
  }
}

/// An identity survives deletion/recreation while any undo record still refers to it.
@MainActor
final class WorkSessionUndoState {
  final class Identity {
    var id: String?
    init(_ id: String) { self.id = id }
  }
  private final class WeakIdentity {
    weak var value: Identity?
    init(_ value: Identity) { self.value = value }
  }
  var pending: Task<Void, Never>?
  private var identities: [String: WeakIdentity] = [:]

  func identity(for id: String) -> Identity {
    identities = identities.filter { $0.value.value != nil }
    if let existing = identities.values.compactMap(\.value).first(where: { $0.id == id }) {
      return existing
    }
    let result = Identity(id)
    identities[id] = WeakIdentity(result)
    return result
  }
}
