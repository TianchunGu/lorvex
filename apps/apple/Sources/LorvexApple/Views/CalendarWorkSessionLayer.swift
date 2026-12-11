import LorvexCore
import SwiftUI

struct CalendarWorkSessionLayer: View {
  @Bindable var store: AppStore
  let day: Date
  let calendar: Calendar
  let sessions: [LorvexWorkSession]
  let hourHeight: CGFloat
  var snapMinutes = 15
  var gesturesBlocked = false
  @Binding var isDragging: Bool
  var dropPreview: DateInterval?
  let create: (DateInterval?) -> Void
  let committed: (LorvexWorkSession) -> Void
  @Environment(\.undoManager) private var undoManager
  @State private var editing: LorvexWorkSession?
  @State private var draft: DateInterval?
  @State private var dragID: String?
  @State private var hoveredID: String?
  @State private var saving = false

  private var productCalendar: Calendar {
    LorvexDateFormatters.gregorianCalendar(timeZone: store.logicalTimeZone)
  }
  private var productDay: Date {
    WorkSessionIntervalMath.gridDay(day, calendar: calendar, timeZone: store.logicalTimeZone)
  }
  private var nextDay: Date { productCalendar.date(byAdding: .day, value: 1, to: productDay) ?? productDay }
  private var bounds: ClosedRange<Date> { productDay...max(productDay, min(nextDay, Date())) }
  private func minute(_ date: Date) -> CGFloat {
    if date >= nextDay { return 1440 }
    if date <= productDay { return 0 }
    let parts = productCalendar.dateComponents([.hour, .minute, .second], from: date)
    return CGFloat((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + CGFloat(parts.second ?? 0) / 60
  }
  private func y(_ date: Date) -> CGFloat { minute(date) / 60 * hourHeight }

  var body: some View {
    TimelineView(.periodic(from: .now, by: 60)) { context in
      let blocks = Self.displayLanes(WorkSessionCalendarLayout.blocks(
        on: productDay, calendar: productCalendar, sessions: sessions, now: context.date),
        minimumMinutes: Double(snapMinutes))
      GeometryReader { geometry in
        ZStack(alignment: .topLeading) {
          Rectangle().fill(LorvexDesign.Palette.accent.opacity(0.035))
            .contentShape(Rectangle()).gesture(createGesture)
            .contextMenu { Button(WorkSessionCopy.add) {
              create(nil)
            } }
          ForEach(blocks) { block in
            intervalBlock(block, width: geometry.size.width / CGFloat(block.laneCount))
              .offset(x: CGFloat(block.lane) * geometry.size.width / CGFloat(block.laneCount),
                y: dragID == block.id ? y(draft?.start ?? block.session.start) : CGFloat(block.startMinute) / 60 * hourHeight)
          }
          if dragID == nil, let preview = draft ?? dropPreview {
            CalendarWorkSessionPreview(interval: preview, timeZone: store.logicalTimeZone,
              conflicting: !WorkSessionIntervalMath.conflicts(preview, sessions: sessions, now: context.date).isEmpty)
              .frame(height: max(18, y(preview.end) - y(preview.start)))
              .offset(y: y(preview.start)).allowsHitTesting(false)
          }
        }
      }
    }
    .disabled(saving)
    .allowsHitTesting(!saving)
    .onDisappear { draft = nil; dragID = nil; isDragging = false }
    .sheet(item: $editing) { session in WorkSessionEditSheet(store: store, session: session, undoManager: undoManager) {} }
  }

  // Minimum hit heights can exceed short stored intervals, so their visual rectangles need lanes too.
  nonisolated private static func displayLanes(
    _ blocks: [WorkSessionCalendarBlock], minimumMinutes: Double
  ) -> [WorkSessionCalendarBlock] {
    var result = blocks.sorted {
      $0.startMinute == $1.startMinute ? $0.id < $1.id : $0.startMinute < $1.startMinute
    }
    var ends: [Double] = []
    for index in result.indices {
      let row = result[index]
      let lane = ends.firstIndex { $0 <= row.startMinute } ?? ends.count
      let end = min(1440, max(row.endMinute, row.startMinute + minimumMinutes))
      if lane == ends.count { ends.append(end) } else { ends[lane] = end }
      result[index].lane = lane
    }
    for index in result.indices { result[index].laneCount = max(1, ends.count) }
    return result
  }

  private func intervalBlock(_ block: WorkSessionCalendarBlock, width: CGFloat) -> some View {
    let row = block.session
    let interval = dragID == row.id ? draft : nil
    let minimum = hourHeight * CGFloat(snapMinutes) / 60
    let top = interval.map { y($0.start) } ?? CGFloat(block.startMinute) / 60 * hourHeight
    let proposed = interval.map { max(minimum, y($0.end) - y($0.start)) }
      ?? max(minimum, CGFloat(block.endMinute - block.startMinute) / 60 * hourHeight)
    let height = max(0, min(proposed, hourHeight * 24 - top))
    let conflicts = interval.map {
      WorkSessionIntervalMath.conflicts($0, sessions: sessions.filter { $0.id != row.id }, now: Date())
    } ?? []
    let needsReview = row.requiresReview || !conflicts.isEmpty
    let color = needsReview ? LorvexDesign.Palette.warning : LorvexDesign.Palette.accent
    let spoken = (needsReview ? WorkSessionCopy.pending : WorkSessionCopy.actual) + ": "
      + row.taskTitle + " · " + WorkSessionCopy.range(row, timeZone: store.logicalTimeZone)
      + " · " + LorvexDurationFormat.seconds(interval?.duration ?? block.seconds)
    return VStack(alignment: .leading, spacing: LorvexDesign.Spacing.hairline) {
      if height >= 36 {
        Label(WorkSessionCopy.actual, systemImage: needsReview ? "exclamationmark.triangle" : "stopwatch")
          .font(LorvexDesign.Typography.tertiaryText.weight(.semibold))
        Text(userContent: row.taskTitle).font(LorvexDesign.Typography.secondaryText).lineLimit(2)
        if height >= 56 {
          Text(interval.map {
            LorvexDateFormatters.clockTime($0.start, timeZone: store.logicalTimeZone) + "–"
              + LorvexDateFormatters.clockTime($0.end, timeZone: store.logicalTimeZone)
          } ?? LorvexDurationFormat.seconds(block.seconds))
            .font(LorvexDesign.Typography.tertiaryText).monospacedDigit()
        }
      } else if height >= 12 {
        HStack(spacing: LorvexDesign.Spacing.xs) {
          Image(systemName: needsReview ? "exclamationmark.triangle" : "stopwatch")
          Text(userContent: row.taskTitle)
        }.font(LorvexDesign.Typography.tertiaryText).lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, LorvexDesign.Spacing.xs)
    .padding(.vertical, height < 36 ? 0 : LorvexDesign.Spacing.hairline)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: CalendarWeekGridMetrics.eventCornerRadius))
    .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
    .frame(width: max(0, width - 1), height: height).clipped()
    .overlay(alignment: .top) { if row.end != nil { grip(row, edit: .start, height: height) } }
    .overlay(alignment: .bottom) { if row.end != nil { grip(row, edit: .end, height: height) } }
    .contentShape(Rectangle())
    .gesture(row.end == nil ? nil : moveGesture(row, edit: .move))
    .onTapGesture { editing = row }
    .lorvexKeyboardActivation { editing = row }
    .onHover { inside in
      lorvexAnimated(LorvexDesign.Motion.fade) { hoveredID = inside ? row.id : nil }
    }
    .help(row.taskTitle + " · " + WorkSessionCopy.range(row, timeZone: store.logicalTimeZone))
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { editing = row }
    .accessibilityLabel(spoken)
    .accessibilityIdentifier("calendar.work.interval")
  }

  private func grip(_ row: LorvexWorkSession, edit: WorkSessionIntervalMath.Edit, height: CGFloat) -> some View {
    Capsule().fill(.primary.opacity(hoveredID == row.id || dragID == row.id ? 0.45 : 0))
      .frame(width: 20, height: 2).frame(maxWidth: .infinity).frame(height: min(8, max(3, height / 4)))
      .contentShape(Rectangle()).highPriorityGesture(moveGesture(row, edit: edit))
      .simultaneousGesture(TapGesture().onEnded { editing = row })
      .calendarResizeCursor()
      .accessibilityHidden(true)
      .accessibilityIdentifier(edit == .start ? "calendar.work.startHandle" : "calendar.work.endHandle")
  }

  private func moveGesture(_ row: LorvexWorkSession, edit: WorkSessionIntervalMath.Edit) -> some Gesture {
    DragGesture(minimumDistance: 6)
      .onChanged { value in
        guard !gesturesBlocked, let end = row.end else { return }
        isDragging = true
        dragID = row.id
        let edges = sessions.filter { $0.id != row.id }.flatMap { [$0.start, $0.end ?? Date()] }
        // Retain offscreen endpoints for a record crossing midnight.
        let permitted = min(productDay, row.start)...max(min(nextDay, Date()), end)
        draft = WorkSessionIntervalMath.adjusted(DateInterval(start: row.start, end: end), edit: edit,
          seconds: value.translation.height / hourHeight * 3600, origin: productDay,
          bounds: permitted, step: snapMinutes, edges: edges, tolerance: 5 / hourHeight * 3600)
      }
      .onEnded { _ in
        guard !gesturesBlocked, row.end != nil, let interval = draft, dragID == row.id else {
          draft = nil; dragID = nil; isDragging = false; return
        }
        saving = true
        Task {
          let result = await store.performCanonicalMutation {
            try await store.adjustRecordedWork(id: row.id, interval: interval, undoManager: undoManager)
          }
          // Publish the canonical row before removing the preview. Reconciliation
          // can await sync fanout without showing the old snapshot or blocking gestures.
          if let result, let updated = result { committed(updated) }
          saving = false
          draft = nil
          dragID = nil
          isDragging = false
          if result != nil { await store.reconcileRecordedWork() }
        }
      }
  }

  private var createGesture: some Gesture {
    DragGesture(minimumDistance: 6)
      .onChanged { value in
        guard !gesturesBlocked else { return }
        isDragging = true
        let first = WorkSessionIntervalMath.gridInstant(day: productDay,
          minute: (value.startLocation.y / hourHeight * 60 / CGFloat(snapMinutes)).rounded() * CGFloat(snapMinutes), calendar: productCalendar)
        let cursor = WorkSessionIntervalMath.gridInstant(day: productDay,
          minute: value.location.y / hourHeight * 60, calendar: productCalendar)
        draft = WorkSessionIntervalMath.adjusted(DateInterval(start: first, duration: 0), edit: .create,
          seconds: cursor.timeIntervalSince(first), origin: productDay, bounds: bounds,
          step: snapMinutes, edges: [], tolerance: 0)
      }
      .onEnded { _ in
        defer { draft = nil; isDragging = false }
        guard !gesturesBlocked, let draft, draft.duration > 0 else { return }
        create(draft)
      }
  }
}

struct CalendarWorkSessionPreview: View {
  let interval: DateInterval
  let timeZone: TimeZone
  var conflicting = false
  var body: some View {
    let color = conflicting ? LorvexDesign.Palette.warning : LorvexDesign.Palette.accent
    Label {
      Text(LorvexDateFormatters.clockTime(interval.start, timeZone: timeZone) + "–"
        + LorvexDateFormatters.clockTime(interval.end, timeZone: timeZone) + " · "
        + LorvexDurationFormat.seconds(interval.duration))
    } icon: { Image(systemName: "stopwatch") }
    .font(LorvexDesign.Typography.tertiaryText).foregroundStyle(color)
    .padding(LorvexDesign.Spacing.xs)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(color.opacity(0.12))
    .overlay { RoundedRectangle(cornerRadius: CalendarWeekGridMetrics.eventCornerRadius)
      .strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
  }
}
