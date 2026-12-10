import AppKit
import LorvexCore
import UniformTypeIdentifiers

/// Mac drag pasteboard metadata identifies the tasks without asking SwiftUI's
/// item providers for their payload before performDrop. Durations come from the
/// app's loaded tasks; an unknown task gets no speculative time-range preview.
@MainActor
final class CalendarTaskDropPreview {
  private var changeCount: Int?
  private var taskIDs: [LorvexTask.ID] = []

  func ranges(startMinute: Int, resolve: (LorvexTask.ID) -> LorvexTask?) -> [Range<Int>] {
    let pasteboard = NSPasteboard(name: .drag)
    return ranges(startMinute: startMinute, changeCount: pasteboard.changeCount,
      readTaskData: { pasteboard.data(forType: NSPasteboard.PasteboardType(UTType.lorvexTask.identifier)) },
      resolve: resolve)
  }

  func ranges(startMinute: Int, changeCount: Int, readTaskData: () -> Data?,
    resolve: (LorvexTask.ID) -> LorvexTask?
  ) -> [Range<Int>] {
    if self.changeCount != changeCount {
      self.changeCount = changeCount
      taskIDs = []
      if let data = readTaskData(),
        let reference = try? JSONDecoder().decode(LorvexTaskRef.self, from: data) {
        taskIDs = reference.taskIDs
      }
    }
    return Self.ranges(startMinute: startMinute, taskIDs: taskIDs, resolve: resolve)
  }

  func actualDuration(resolve: (LorvexTask.ID) -> LorvexTask?) -> Int {
    _ = ranges(startMinute: 0, resolve: resolve)
    return taskIDs.first.flatMap(resolve)?.estimatedMinutes ?? 30
  }

  static func task(id: LorvexTask.ID, in store: AppStore) -> LorvexTask? {
    store.todayTask(id: id)
      ?? store.scheduledTasks.first { $0.id == id }
      ?? store.calendarUnplannedTasks?.first { $0.id == id }
  }

  static func ranges(startMinute: Int, taskIDs: [LorvexTask.ID],
    resolve: (LorvexTask.ID) -> LorvexTask?
  ) -> [Range<Int>] {
    var cursor = startMinute
    var result: [Range<Int>] = []
    var seen = Set<LorvexTask.ID>()
    for id in taskIDs where seen.insert(id).inserted {
      guard let task = resolve(id) else { return [] }
      let range = task.time(startingAt: cursor)
      result.append(range)
      cursor = range.upperBound
    }
    return result
  }
}
