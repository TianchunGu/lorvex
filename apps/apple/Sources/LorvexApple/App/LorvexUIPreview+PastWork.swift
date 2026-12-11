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
        let now = Date()
        let seedCalendar = LorvexDateFormatters.gregorianCalendar(timeZone: store.logicalTimeZone)
        let seedNow = min(now, LorvexPreviewClock.now(in: seedCalendar))
        let recorded = try await store.core.loadWorkSessions(taskID: nil)
        let recent = WorkSessionIntervalMath.defaultRange(day: nil, now: seedNow,
          timeZone: store.logicalTimeZone, sessions: recorded)
        if recent.duration > 0 {
          _ = try await store.core.createWorkSession(taskID: task.id,
            startedAt: recent.start, endedAt: recent.end)
        }
        await store.refresh()
        store.selection = .today
        try? await Task.sleep(for: .seconds(1))
        await emitStop("work-today")
        for mode in [CalendarPresentationMode.week, .day] {
          previewDefaults.set(mode.rawValue, forKey: "calendar.workspace.mode")
          store.selection = .tasks
          try? await Task.sleep(for: .milliseconds(300))
          store.selection = .calendar
          try? await Task.sleep(for: .seconds(1))
          await emitStop(mode == .day ? "work-calendar-day" : "work-calendar-week")
        }
        await capture(
          TaskWorkSessionSection(store: store, task: task).padding().frame(width: 320),
          name: "work-task")
        await capture(WorkSessionCreateSheet(store: store, task: task) {}, name: "work-create")
        await capture(WorkSessionCreateSheet(store: store,
          initialInterval: DateInterval(start: now.addingTimeInterval(-1800), end: now)) {},
          name: "work-create-search")
        let range = WorkSessionCreateSheet.defaultRange(
          day: day, now: Date(), timeZone: store.logicalTimeZone)
        let existing = try await store.core.createWorkSession(
          taskID: task.id, startedAt: range.start, endedAt: range.end)
        await capture(WorkSessionEditSheet(store: store, session: existing) {}, name: "work-edit")
        await capture(WorkSessionCreateSheet(store: store, task: task,
          initialInterval: DateInterval(start: range.end.addingTimeInterval(600), duration: 300)) {},
          name: "work-short-interval")
        await capture(
          WorkSessionDayPanel(store: store, date: day).padding().frame(width: 600),
          name: "work-review")
        await capture(
          WorkSessionCreateSheet(store: store, day: day, selectedTaskID: task.id, initialInterval: range) {},
          name: "work-overlap")
        for offset in [300.0, 600.0] {
          _ = try await store.core.createWorkSession(
            taskID: task.id, startedAt: range.start.addingTimeInterval(offset),
            endedAt: range.end, allowOverlap: true)
        }
        await capture(
          WorkSessionCreateSheet(store: store, day: day, selectedTaskID: task.id, initialInterval: range) {},
          name: "work-overlap-many")
        let rows = try await store.core.loadWorkSessions(taskID: task.id)
        if let overlapping = rows.first(where: { $0.hasOverlap }) {
          await capture(WorkSessionEditSheet(store: store, session: overlapping) {}, name: "work-edit-overlap")
        }
        let midnight = WorkSessionIntervalMath.defaultRange(day: "2025-03-13", now: now,
          timeZone: store.logicalTimeZone).start
        let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: store.logicalTimeZone)
        let startOfDay = calendar.startOfDay(for: midnight)
        await capture(WorkSessionCreateSheet(store: store, task: task,
          initialInterval: DateInterval(start: startOfDay.addingTimeInterval(-1200), duration: 2400)) {},
          name: "work-cross-midnight")
        let oneMinute = DateInterval(start: seedNow.addingTimeInterval(-60), end: seedNow)
        await capture(LorvexTimeChipPopover(date: oneMinute.end,
          allowedRange: WorkSessionIntervalMath.endRange(oneMinute, now: seedNow),
          minuteAdjustment: true, onSet: { _ in })
          .environment(\.timeZone, store.logicalTimeZone), name: "work-minute-precision")
      } catch {
        emit("Past work preview failed: \(error)")
      }
    }
  }
#endif
