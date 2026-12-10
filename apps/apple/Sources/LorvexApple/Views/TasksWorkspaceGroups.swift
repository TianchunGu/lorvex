import LorvexCore
import SwiftUI

/// A nil priority identifies the Audit table's resolved section.
struct TaskPriorityGroup: Identifiable {
  let priority: LorvexTask.Priority?
  let tasks: [LorvexTask]
  let overdue: Int
  let hasMore: Bool

  var id: String { priority?.rawValue.lowercased() ?? "closed" }
  var countText: String { tasks.count.formatted() + (hasMore ? "+" : "") }

  static func queue(
    _ tasks: [LorvexTask], keepEmpty: Bool, hasMore: Bool, logicalDay: String
  ) -> [Self] {
    let buckets = Dictionary(grouping: tasks, by: \.priority)
    return LorvexTask.Priority.allCases.compactMap { priority in
      let rows = buckets[priority] ?? []
      guard keepEmpty || !rows.isEmpty else { return nil }
      // NULL priorities display as Normal but sort after Low in Core.
      // Normal can therefore gain rows even after a loaded Low tier.
      return Self(priority: priority, tasks: rows, logicalDay: logicalDay,
        hasMore: hasMore && (priority >= (tasks.last?.priority ?? .p1) || priority == .p2))
    }
  }

  static func audit(
    _ tasks: [LorvexTask], sortOrder: [KeyPathComparator<LorvexTask>], logicalDay: String
  ) -> [Self] {
    let buckets = Dictionary(grouping: tasks) { $0.status.isResolved ? nil : $0.priority }
    let priorities: [LorvexTask.Priority?] = LorvexTask.Priority.allCases + [nil]
    return priorities.compactMap { priority in
      guard let rows = buckets[priority] else { return nil }
      return Self(priority: priority, tasks: rows.sorted(using: sortOrder), logicalDay: logicalDay)
    }
  }

  private init(priority: LorvexTask.Priority?, tasks: [LorvexTask], logicalDay: String, hasMore: Bool = false) {
    self.priority = priority
    self.tasks = tasks
    self.overdue = tasks.count { LorvexTaskSections.isOverdue($0, logicalDay: logicalDay) }
    self.hasMore = hasMore
  }
}

struct TaskPrioritySignal: View {
  let priority: LorvexTask.Priority
  var isResolved = false
  static let width = LorvexDesign.Spacing.l

  var body: some View {
    // cellularbars has four variable layers; use the first three.
    Image(systemName: "cellularbars", variableValue: Double(4 - priority.tier) / 4)
      .font(LorvexDesign.Typography.tertiaryText)
      .foregroundStyle(isResolved ? LorvexDesign.Palette.priorityLow
        : priority == .p1 ? LorvexDesign.Palette.priorityHigh : LorvexDesign.Palette.priorityNormal)
      .frame(width: Self.width)
      .accessibilityHidden(true)
  }
}

struct TaskPriorityGroupLabel: View {
  let group: TaskPriorityGroup

  var body: some View {
    HStack(spacing: LorvexDesign.Spacing.s) {
      if let priority = group.priority {
        TaskPrioritySignal(priority: priority)
        Text(priority.localizedName)
      } else {
        Text(LocalizedStringResource("tasks.section.closed", defaultValue: "Closed",
          table: "Localizable", bundle: LorvexL10n.bundle))
      }
      Text(group.countText)
        .foregroundStyle(.secondary)
        .monospacedDigit()
      if group.overdue > 0 {
        Text(LocalizedStringResource("tasks.section.overdue_count", defaultValue: "\(group.overdue) overdue",
          table: "Localizable", bundle: LorvexL10n.bundle))
          .foregroundStyle(LorvexDesign.Palette.overdue)
      }
    }
    .font(LorvexDesign.Typography.secondaryText.weight(.semibold))
    .accessibilityElement(children: .combine)
  }
}
