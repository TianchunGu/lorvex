import LorvexCore
import SwiftUI

extension TasksView {
  var priorityGroups: [TaskPriorityGroup] {
    if isTableMode {
      return TaskPriorityGroup.audit(visibleTaskPool, sortOrder: tableSortOrder, logicalDay: store.logicalTodayDateString)
    }
    return TaskPriorityGroup.queue(visibleOpenTasks,
      keepEmpty: !store.hasActiveSearch && store.taskWorkspacePriorityFilter == nil && !allSectionsEmpty,
      hasMore: store.taskWorkspaceHasMore(status: .open), logicalDay: store.logicalTodayDateString)
  }

  func auditExpansion(_ priority: LorvexTask.Priority?) -> Binding<Bool> {
    if store.hasActiveSearch { return searchExpansion(key: "audit.\(priority?.rawValue ?? "closed")") }
    return switch priority {
    case .p1: $auditHigh
    case .p2: $auditNormal
    case .p3: $auditLow
    case nil: $auditClosed
    }
  }

  func queueExpansion(_ priority: LorvexTask.Priority) -> Binding<Bool> {
    if store.hasActiveSearch { return searchExpansion(key: "queue.\(priority.rawValue)") }
    return switch priority {
    case .p1: $queueHigh
    case .p2: $queueNormal
    case .p3: $queueLow
    }
  }

  private func searchExpansion(key: String) -> Binding<Bool> {
    Binding(
      get: { !collapsedSearchGroups.contains(key) },
      set: { expanded in
        if expanded { collapsedSearchGroups.remove(key) }
        else { collapsedSearchGroups.insert(key) }
      })
  }

  func visibleOrderedTaskIDs(in groups: [TaskPriorityGroup]) -> [LorvexTask.ID] {
    TaskPriorityGroup.visibleIDs(in: groups, later: !isTableMode && laterExpansion.wrappedValue ? visibleLaterTasks : [],
      history: !isTableMode && historyExpansion.wrappedValue ? visibleHistoryTaskPool : []) { group in
      if isTableMode { return auditExpansion(group.priority).wrappedValue }
      return group.priority.map { queueExpansion($0).wrappedValue } == true
    }
  }
}

extension TaskPriorityGroup {
  static func visibleIDs(
    in groups: [Self], later: [LorvexTask], history: [LorvexTask], isExpanded: (Self) -> Bool
  ) -> [LorvexTask.ID] {
    groups.filter(isExpanded).flatMap { $0.tasks.map(\.id) } + later.map(\.id) + history.map(\.id)
  }
}
