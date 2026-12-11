import Foundation
import LorvexCore

struct CalendarWorkSessionDraft: Identifiable {
  let id = UUID()
  let interval: DateInterval?
  var day: String? = nil
  var taskID: String? = nil
}
