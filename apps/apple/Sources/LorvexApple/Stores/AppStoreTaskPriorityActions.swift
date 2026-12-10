import Foundation
import LorvexCore

extension AppStore {
  func changeTaskPriority(_ ids: [LorvexTask.ID], to priority: LorvexTask.Priority, undoManager: UndoManager?) async {
    let changes = ids.map { TaskPriorityAssignment(id: $0, priority: priority) }
    guard let before = await performCanonicalMutation({ try await core.applyTaskPriorities(changes) }),
      !before.isEmpty else { return }
    let redo = before.map { TaskPriorityAssignment(id: $0.id, priority: priority) }
    registerPriorityUndo(before, redo: redo, manager: undoManager)
    await refreshAfterPriorityChange()
  }

  private func registerPriorityUndo(
    _ undo: [TaskPriorityAssignment], redo: [TaskPriorityAssignment], manager: UndoManager?
  ) {
    guard let manager else { return }
    manager.registerUndo(withTarget: self) { [weak manager] store in
      MainActor.assumeIsolated {
        store.registerPriorityUndo(redo, redo: undo, manager: manager)
        Task { @MainActor in
          if await store.performCanonicalMutation({ try await store.core.applyTaskPriorities(undo) }) != nil {
            await store.refreshAfterPriorityChange()
          }
        }
      }
    }
    manager.setActionName(String(localized: "task.action.change_priority", defaultValue: "Change Priority",
      table: "Localizable", bundle: LorvexL10n.bundle))
  }

  private func refreshAfterPriorityChange() async {
    await reconcileAfterCommittedMutation(source: "task.priority") {
      today = try await core.loadToday()
      try await afterSelectedTaskMutation()
    }
  }
}
