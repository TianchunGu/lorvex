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
    if changeCount != pasteboard.changeCount {
      taskIDs = []
      if let data = pasteboard.data(forType: NSPasteboard.PasteboardType(UTType.lorvexTask.identifier)),
        let reference = try? JSONDecoder().decode(LorvexTaskRef.self, from: data) {
        taskIDs = reference.taskIDs
        changeCount = pasteboard.changeCount
      }
    }
    return Self.ranges(startMinute: startMinute, taskIDs: taskIDs, resolve: resolve)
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
