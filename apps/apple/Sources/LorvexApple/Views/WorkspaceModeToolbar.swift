import LorvexCore
import SwiftUI

/// The window owns principal and Calendar action items beside search. Workspaces supply
/// bindings through their live content owner rather than owning retiring copies
/// of the same native toolbar identifier during navigation transitions.
/// The selected workspace claims its slot before the asynchronous owner arrives;
/// publishing bindings only updates content, never appends a late principal item.
struct WorkspaceModeToolbar: ToolbarContent {
  let store: AppStore
  let context: WorkspaceToolbarContext

  var body: some ToolbarContent {
    if store.selection == .calendar {
      ToolbarItem(id: "calendar.viewmode", placement: .principal) {
        if let layout = context.layout(for: .calendar), let mode = layout.calendarMode {
          WorkspaceCenteredToolbarContent(layout: layout) { CalendarModePicker(mode: mode) }
        } else {
          Color.clear.frame(width: 1, height: 1)
        }
      }
      CalendarWorkspaceActions(
        showsPlanRail: context.layout(for: .calendar)?.calendarPlanRail ?? .constant(false),
        createEvent: { context.layout(for: .calendar)?.calendarCreateEvent?() })
    } else if store.selection == .reviews, !store.hasActiveSearch {
      ToolbarItem(id: "reviews.mode", placement: .principal) {
        if let layout = context.layout(for: .reviews), let mode = layout.reviewMode {
          WorkspaceCenteredToolbarContent(layout: layout) { ReviewModePicker(mode: mode) }
        } else {
          Color.clear.frame(width: 1, height: 1)
        }
      }
    }
  }
}
