import LorvexCore
import SwiftUI

extension CalendarWeekGridView {
  var workCalendar: Calendar { LorvexDateFormatters.gregorianCalendar(timeZone: store.logicalTimeZone) }

  func workDay(_ day: Date) -> Date {
    WorkSessionIntervalMath.gridDay(day, calendar: calendar, timeZone: store.logicalTimeZone)
  }

  func showsWorkLane(_ day: CalendarGridDay) -> Bool {
    guard workDay(day.date) <= Date() else { return false }
    return visibleDayCount == 1 || !WorkSessionCalendarLayout.blocks(
      on: workDay(day.date), calendar: workCalendar, sessions: workSessions, now: Date()).isEmpty
  }

  var workLaneLegend: some View {
    HStack(spacing: 0) {
      Color.clear.frame(width: gutterWidth)
      GeometryReader { geometry in
        HStack(spacing: 0) {
          Text(WorkSessionEditorCopy.planned).frame(width: geometry.size.width * 0.58)
          Label(WorkSessionCopy.actual, systemImage: "stopwatch").frame(width: geometry.size.width * 0.42)
        }
        .font(LorvexDesign.Typography.tertiaryText).foregroundStyle(.secondary)
      }
    }.frame(height: 22).accessibilityIdentifier("calendar.work.legend")
  }

  func productMinute(_ date: Date) -> Int {
    let parts = workCalendar.dateComponents([.hour, .minute], from: date)
    return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
  }

  func workSelection(_ draft: CreateDraft, day: Date) -> DateInterval? {
    let range = timelineScale.creation(from: draft.startY, to: draft.currentY)
    let start = WorkSessionIntervalMath.gridInstant(day: workDay(day), minute: Double(range.lowerBound), calendar: workCalendar)
    let end = min(Date(), WorkSessionIntervalMath.gridInstant(day: workDay(day), minute: Double(range.upperBound), calendar: workCalendar))
    guard start < end else { return nil }
    return DateInterval(start: start, end: end)
  }

  func actualDropRange(day: Date, minute: Int, duration: Int? = nil) -> DateInterval? {
    let length = duration ?? taskDropPreview.actualDuration { CalendarTaskDropPreview.task(id: $0, in: store) }
    return WorkSessionIntervalMath.dropRange(day: workDay(day), minute: minute,
      duration: length, now: Date(), calendar: workCalendar)
  }

  func showWorkCreate(_ draft: CalendarWorkSessionDraft) {
    if workCreateSheet == nil { workCreateSheet = draft } else { pendingWorkCreates.append(draft) }
  }

  func dropRecordedWork(ids: [String], day: Date, minute: Int) async {
    var cursor = minute
    let endOfDay = workCalendar.date(byAdding: .day, value: 1, to: workDay(day)) ?? Date()
    let limit = min(Date(), endOfDay)
    for id in ids {
      do {
        let task = try await store.core.loadTask(id: id)
        guard let interval = actualDropRange(day: day, minute: cursor,
          duration: task.estimatedMinutes ?? 30) else { continue }
        let rows = try await store.core.loadWorkSessions(taskID: nil)
        if !WorkSessionIntervalMath.conflicts(interval, sessions: rows, now: Date()).isEmpty {
          showWorkCreate(CalendarWorkSessionDraft(interval: interval, taskID: id))
        } else {
          let result = await store.performCanonicalMutation {
            do {
              _ = try await store.createRecordedWork(taskID: id, interval: interval,
                allowOverlap: false, undoManager: undoManager)
              return true
            } catch LorvexCoreError.validation(field: "allow_overlap", message: _) {
              return false
            }
          }
          if result == false {
            showWorkCreate(CalendarWorkSessionDraft(interval: interval, taskID: id))
          } else if result == true {
            workSessions = try await store.core.loadWorkSessions(taskID: nil)
            await store.reconcileRecordedWork()
          }
        }
        if interval.end >= limit { break }
        cursor = productMinute(interval.end)
      } catch { await store.presentUserFacingError(error) }
    }
  }
}
