#if DEBUG
  import AppKit
  import LorvexCore
  import SwiftUI

  extension LorvexUIPreview {
    /// Focused tour over the preview's in-memory database. Render the actual
    /// panel and sheet views at inspector and sheet widths in each appearance.
    @MainActor
    static func capturePastWork(store: AppStore, beside main: NSWindow) async {
      func capture(_ view: some View, name: String) async {
        let window = makeSheetWindow(AnyView(view), beside: main)
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(500))
        if let size = window.contentView?.fittingSize { window.setContentSize(size) }
        emit("LORVEX_UI_PREVIEW_WINDOW=\(window.windowNumber)")
        await emitStop(name)
        window.orderOut(nil)
      }
      do {
        let task = try await store.core.createTask(
          title:
            "Review the revised project timeline and document the outstanding questions for the next planning meeting",
          notes: "")
        let day = "2025-03-12"
        await capture(
          TaskWorkSessionSection(store: store, task: task).padding().frame(width: 320),
          name: "work-task")
        await capture(WorkSessionCreateSheet(store: store, task: task) {}, name: "work-create")
        let range = WorkSessionCreateSheet.defaultRange(
          day: day, now: Date(), timeZone: store.logicalTimeZone)
        _ = try await store.core.createWorkSession(
          taskID: task.id, startedAt: range.start, endedAt: range.end)
        await capture(
          WorkSessionDayPanel(store: store, date: day).padding().frame(width: 600),
          name: "work-review")
        await capture(
          WorkSessionCreateSheet(store: store, day: day, selectedTaskID: task.id) {},
          name: "work-overlap")
        for offset in [300.0, 600.0] {
          _ = try await store.core.createWorkSession(
            taskID: task.id, startedAt: range.start.addingTimeInterval(offset),
            endedAt: range.end, allowOverlap: true)
        }
        await capture(
          WorkSessionCreateSheet(store: store, day: day, selectedTaskID: task.id) {},
          name: "work-overlap-many")
      } catch {
        emit("Past work preview failed: \(error)")
      }
    }
  }
#endif
