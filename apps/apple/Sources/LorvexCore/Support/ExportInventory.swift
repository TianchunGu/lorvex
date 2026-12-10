import Foundation

/// User-facing category inventory shared by native backup containers.
enum ExportInventory {
  static func counts(for payload: LorvexDataExportPayload) -> [String: Int] {
    var counts: [String: Int] = [:]
    func count(_ category: LorvexDataExportCategory, _ value: Int?) {
      if let value { counts[category.rawValue] = value }
    }
    count(.tasks, payload.tasks?.count)
    count(.lists, payload.lists?.count)
    count(.tags, payload.tags?.count)
    count(.habits, payload.habits?.count)
    if payload.calendarEvents != nil || payload.calendarSeriesCutovers != nil {
      count(.calendarEvents, payload.calendarEvents?.count ?? 0)
    }
    count(.dailyReviews, payload.dailyReviews?.count)
    count(.dailyBriefings, payload.dailyBriefings?.count)
    count(.taskCalendarEventLinks, payload.taskCalendarEventLinks?.count)
    count(.memory, payload.memory?.count)
    count(.preferences, payload.preferences?.count)
    return counts
  }
}
