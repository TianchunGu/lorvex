import LorvexCore
import SwiftUI

/// Native week timeline view: a left hour gutter
/// (absolute time axis), seven day columns, events positioned as blocks by
/// start time + duration with overlap-lane packing, an all-day strip on top,
/// and a live "now" indicator on today's column.
///
/// The visible week (`weekStart`) drives the data fetch through the caller, so
/// only the visible range is loaded. Tapping a block opens edit; tapping an
/// empty slot prefills create-at-that-time.
///
/// Today's day rail is the same grid for one day (``TodayDayRail``): it
/// leaves out the day header, drops the all-day strip while the day has no
/// all-day event, and supplies today's own timed tasks.
struct CalendarWeekGridView: View {
  @Bindable var store: AppStore
  let weekStart: Date
  var visibleDayCount: Int = 7
  let selectEvent: (CalendarTimelineEvent) -> Void
  /// Right-click "Edit" on an editable event block. Defaults to a no-op for
  /// callers (e.g. previews) that don't wire the context menu.
  var editEvent: (CalendarTimelineEvent) -> Void = { _ in }
  /// Right-click "Delete" on an editable event block (raises the workspace's
  /// confirmation / occurrence-scope dialog).
  var requestDeleteEvent: (CalendarTimelineEvent) -> Void = { _ in }
  let openTask: (LorvexTask) -> Void
  /// Opens the create-event sheet pre-filled with a start instant + duration.
  /// Duration is in minutes; tap-to-create passes a default (60), drag-to-
  /// create on the empty slot passes the snapped dragged duration.
  let createAt: (Date, Int, Int) -> Void
  /// Whether the row of day names and numbers stands above the grid. A host
  /// that names the one day it shows itself leaves the row out.
  var showsDayHeader = true
  /// Whether the all-day strip is left out while no shown day has anything
  /// in it.
  var hidesEmptyAllDayStrip = false
  /// The tasks the grid draws, when the host holds them itself; nil draws the
  /// calendar's loaded range (``AppStore/scheduledTasks``).
  var tasks: [LorvexTask]? = nil

  @State var timelineScale = CalendarTimelineScale.initial
  @State var magnificationAnchor: CalendarTimelineZoomAnchor?
  var hourHeight: CGFloat { timelineScale.hourHeight }
  var snapMinutes: Int { timelineScale.snapMinutes }
  var hasActiveDrag: Bool {
    createDraft != nil || rescheduleDraft != nil || timeDropTarget != nil || dropTargetedDay != nil
  }
  /// The one width the header, the all-day strip and the hour gutter keep for
  /// their leading column, so every day column starts at the same place in all
  /// three: wide enough for the display locale's widest hour label and the
  /// widest word of the all-day label, each on one line.
  var gutterWidth: CGFloat {
    CalendarWeekGridMetrics.gutterWidth(
      fittingHourLabels: LorvexDateFormatters.hourLabels(timeZone: calendar.timeZone),
      allDayLabel: allDayLabel)
  }
  /// Maximum simultaneous lanes shown per day column before the "+N more" overflow badge appears.
  let maxDisplayedLanes = 3
  // The environment calendar lays out civil day labels and the locale's first
  // weekday. The product clock separately determines today and the now line.
  @Environment(\.calendar) var calendar
  @Environment(\.undoManager) var undoManager
  /// Minimum drag distance before a move gesture is recognised, so a tap
  /// still selects the event instead of starting a drag.
  static let dragMinimumDistance: CGFloat = 6
  /// Minimum block duration the resize handle can produce. Tied to the layout's
  /// render clamp so a resized block can't end up shorter than the height the
  /// grid will actually draw it at (which would desync the end-edge handle).
  static let minimumBlockMinutes = CalendarGridModel.minBlockMinutes

  @State private var workSessions: [LorvexWorkSession] = []

  @State var rescheduleDraft: RescheduleDraft? = nil
  @State var createDraft: CreateDraft? = nil
  /// Where a task dragged over the time grid would start if it were dropped
  /// now, driving the drop indicator; nil while no task is over the grid.
  @State var timeDropTarget: TimeDropTarget? = nil
  @State var taskDropPreview = CalendarTaskDropPreview()
  /// Day column currently hovered by a dragged task pill (all-day strip),
  /// driving the drop-target highlight.
  @State var dropTargetedDay: Date? = nil
  /// Block under the pointer: an event's id or a task block's
  /// ``CalendarGridTaskBlock/id``. Resize grips are drawn only for it and for
  /// the selected block, so a dense week grid is not peppered with permanent
  /// marks that read as stray rules rather than affordances. The grips'
  /// transparent hit area stays live either way, so the resize cursor and the
  /// drag arm the moment the pointer reaches a block edge.
  @State var hoveredBlockID: String? = nil
  @State private var overflowPopoverDayID: CalendarGridDay.ID? = nil
  /// Where the time axis is scrolled to. The person's scrolling moves it, and
  /// so do the scrolls ``timeAxis`` asks for.
  @State var timeAxisPosition = ScrollPosition(edge: .top)
  /// Decides when the grid puts the axis on its anchor hour
  /// (``CalendarTimeAxisTracker``).
  @State var timeAxis = CalendarTimeAxisTracker()
  /// Day column whose all-day "+N more" popover is open. Internal (not private)
  /// so the all-day strip in `CalendarWeekGridChrome` can drive it.
  @State var allDayOverflowDayID: CalendarGridDay.ID? = nil

  struct RescheduleDraft: Equatable {
    /// The id of the block being dragged: an event block's event id or a task
    /// block's ``CalendarGridTaskBlock/id``.
    let blockID: String
    let kind: Kind
    var translation: CGSize
    var columnWidth: CGFloat
    enum Kind { case move, resize, resizeTop }

    /// The time of day a block that spans `time` lands on if this drag is
    /// released now: the whole block moved for a move, its end for a bottom
    /// resize, its start for a top resize. `minimumLength` is the shortest
    /// block a resize leaves.
    func landedTime(of time: Range<Int>, hourHeight: CGFloat, minimumLength: Int,
      snap: Int = CalendarGridMove.snapMinutes
    ) -> Range<Int> {
      switch kind {
      case .move:
        let landing = CalendarGridMove.landing(
          startMinute: time.lowerBound, duration: time.count, translation: translation,
          hourHeight: hourHeight, columnWidth: 0, dayIndex: 0, dayCount: 1, snap: snap)
        return landing.startMinute..<landing.startMinute + time.count
      case .resize, .resizeTop:
        return CalendarGridMove.resized(
          time, edge: kind == .resize ? .end : .start, translationHeight: translation.height,
          hourHeight: hourHeight, minimumLength: minimumLength, snap: snap)
      }
    }
  }

  /// A task dragged over a day column of the time grid: the column and the
  /// start, in minutes, that dropping it there would give it.
  struct TimeDropTarget: Equatable {
    let dayIndex: Int
    var startMinute: Int
    var ranges: [Range<Int>] = []
  }

  /// Drag-to-create preview state: which day column the user pressed on, and
  /// the start + current Y inside that column (in points). The view renders
  /// the snapped range that releasing the gesture would create.
  struct CreateDraft: Equatable {
    let dayIndex: Int
    var startY: CGFloat
    var currentY: CGFloat
  }

  private var days: [CalendarGridDay] {
    CalendarGridModel.buildDays(
      rangeStart: weekStart,
      dayCount: visibleDayCount,
      calendar: calendar,
      events: store.calendarTimeline?.events ?? [],
      tasks: tasks ?? store.scheduledTasks,
      dayKeyFor: { AppStore.ymdFormatter.string(from: $0) }
    )
  }

  private var totalHeight: CGFloat { hourHeight * 24 }

  /// Carries out a scroll ``timeAxis`` asks for.
  private func scrollTimeAxis(_ request: CalendarTimeAxisTracker.Request?) {
    guard let request else { return }
    if request.isAnimated {
      lorvexAnimated(LorvexDesign.Motion.quick) {
        timeAxisPosition.scrollTo(y: request.offset)
      }
    } else {
      // One turn of the main actor later: a scroll asked during the layout
      // pass that reports the scroll view's size is dropped.
      Task { @MainActor in
        guard timeAxis.stillWants(request) else { return }
        timeAxisPosition.scrollTo(y: request.offset)
      }
    }
  }

  var productClock: LorvexProductDayClock {
    LorvexProductDayClock(logicalDay: store.logicalTodayDateString, timeZone: store.logicalTimeZone)
  }

  var body: some View {
    let columns = days
    let anchorHour = CalendarGridModel.initialScrollAnchorHour(
      for: columns, todayKey: productClock.logicalDay, nowMinute: productClock.nowMinutes())
    // The axis stands on `anchorHour` until the person scrolls it. A change
    // of the signature puts it there again wherever it stands; the signature
    // keys off the anchor the days' content gives without the clock, so a
    // clock tick cannot pull the person away from where they scrolled to.
    let scrollSignature = calendarWeekScrollAnchorSignature(
      columns: columns,
      anchorHour: CalendarGridModel.initialScrollAnchorHour(for: columns),
      weekStart: weekStart)
    VStack(spacing: 0) {
      if showsDayHeader {
        header(columns)
        Divider()
      }
      if !hidesEmptyAllDayStrip || columns.contains(where: { !$0.allDayEvents.isEmpty || !$0.scheduledTasks.isEmpty }) {
        allDayStrip(columns)
        Divider()
      }
      timelineZoomMenu
      ScrollView {
        HStack(alignment: .top, spacing: 0) {
          hourGutter()
          ForEach(Array(columns.enumerated()), id: \.element.id) { index, day in
            dayColumn(day, dayIndex: index, totalDays: columns.count)
              // Draw the column separator as a trailing overlay rather than an
              // interleaved `Divider()`: a layout-consuming divider made each
              // grid column ~1pt narrower than the matching header / all-day
              // column, so event blocks and the now-line drifted left of their
              // day number. A zero-width overlay keeps all three rows on
              // identical `maxWidth: .infinity` columns.
              .overlay(alignment: .trailing) {
                Rectangle()
                  .fill(Color(nsColor: .separatorColor))
                  .frame(width: 1)
              }
          }
        }
        .frame(height: totalHeight)
      }
      // No scroller on the time axis. While one is shown the scroll view
      // narrows its content, so the seven day columns shrink under a header
      // and all-day strip that are laid out above the scroll view at full
      // width: every day number drifts right of the column it names, by the
      // scroller's width at the last day, and an all-day pill overhangs into
      // the next day. Suppressing it keeps one column geometry at all times,
      // and the grid loses nothing — the hour gutter already says where the
      // view sits in the day, which is all a scroller would report.
      .scrollIndicators(.never)
      .background {
        CalendarTimelineMagnification(magnify: magnifyTimeline)
      }
      // The grid reports the axis's geometry, the person's scrolling, and each
      // change of the anchor to `timeAxis`, and carries out the scrolls it
      // asks for. Asking once on appear is not enough: the workspace a window
      // opens on appears before the window lays it out, and a scroll asked of
      // a scroll view without a settled size is dropped.
      .scrollPosition($timeAxisPosition)
      .onScrollGeometryChange(
        for: CalendarTimeAxisGeometry.self, of: CalendarTimeAxisGeometry.init
      ) { _, axis in
        scrollTimeAxis(
          timeAxis.geometryChanged(to: axis, anchorHour: anchorHour, hourHeight: hourHeight))
      }
      .onScrollPhaseChange { _, phase in
        if phase == .interacting || phase == .tracking { timeAxis.personScrolled() }
      }
      .onChange(of: anchorHour) { _, hour in
        scrollTimeAxis(timeAxis.anchorMoved(toHour: hour, hourHeight: hourHeight))
      }
      .onChange(of: scrollSignature) { _, _ in
        scrollTimeAxis(timeAxis.rangeChanged(anchorHour: anchorHour, hourHeight: hourHeight))
      }
      .onChange(of: weekStart) { _, _ in
        // The grid identity is reused across week navigation, so an interrupted
        // drag (resign-key, mid-drag refresh) would otherwise strand its
        // translucent draft rectangle on the new week. Clear both drafts.
        magnificationAnchor = nil
        createDraft = nil
        rescheduleDraft = nil
        dropTargetedDay = nil
        timeDropTarget = nil
      }
      .onDisappear {
        magnificationAnchor = nil
        createDraft = nil
        rescheduleDraft = nil
        dropTargetedDay = nil
        timeDropTarget = nil
      }
      .overlay(alignment: .top) {
        // An empty range stays a bare grid: the empty hours already say nothing
        // is scheduled, and the toolbar's add button creates an event. Only a
        // blocked-access grid gets a banner, since there the emptiness means
        // "Calendar access is off," not "nothing scheduled."
        if isEmptyWeek(columns), EventKitAuthorizationHelper().needsSettingsRecovery {
          CalendarWeekAuthorizeOverlay()
            .padding(.top, LorvexDesign.Spacing.l)
            .padding(.leading, gutterWidth)
            .padding(.horizontal, LorvexDesign.Spacing.l)
        }
      }
    }
    .task(id: store.taskDataGeneration) {
      do {
        let loaded = try await store.core.loadWorkSessions(taskID: nil)
        guard !Task.isCancelled else { return }
        workSessions = loaded
      } catch {
        guard !Task.isCancelled else { return }
        await store.presentUserFacingError(error)
      }
    }
  }

  private func isEmptyWeek(_ columns: [CalendarGridDay]) -> Bool {
    columns.allSatisfy { day in
      day.isEmpty && WorkSessionCalendarLayout.blocks(on: day.date, calendar: calendar,
        sessions: workSessions, now: Date()).isEmpty
    }
  }

  // MARK: Day column

  private func dayColumn(
    _ day: CalendarGridDay, dayIndex: Int, totalDays: Int
  ) -> some View {
    GeometryReader { geo in
      let hasWork = !WorkSessionCalendarLayout.blocks(on: day.date, calendar: calendar,
        sessions: workSessions, now: Date()).isEmpty
      let width = hasWork ? geo.size.width * 0.58 : geo.size.width
      ZStack(alignment: .topLeading) {
        // Hour grid lines.
        VStack(spacing: 0) {
          ForEach(0..<24, id: \.self) { _ in
            CalendarWeekGridHourCell(hourHeight: hourHeight, snapMinutes: snapMinutes)
          }
        }

        // A task dragged over this column tints it, and the indicator below
        // marks the start it would take.
        if timeDropTarget?.dayIndex == dayIndex {
          Rectangle()
            .fill(.tint.opacity(0.07))
            .allowsHitTesting(false)
        }

        // The now line sits under the blocks (their zIndex lifts them above
        // it), which are opaque, so it runs through the free time and never
        // across a block's title. Scope the per-minute tick to just the
        // now-guide so the rest of the grid (event blocks, grid lines,
        // interaction overlays) is not rebuilt every 60 seconds. Today gets the
        // red live now-line; adjacent days get a faint guide at the same
        // time-of-day for cross-column reading.
        TimelineView(.periodic(from: .now, by: 60)) { context in
          if let minutes = productClock.nowMinutes(at: context.date) {
            nowLine(minutes: minutes, isToday: isToday(day.date))
          }
        }
        .allowsHitTesting(false)

        // Empty-slot interaction overlay sits BEHIND the event blocks in
        // z-order so blocks catch their own taps / drags first; empty-area
        // hits fall through to this layer. Tap → create-at-time with default
        // 60-min duration; drag → create-with-custom-duration. Drag has
        // `minimumDistance: 6` so taps still fire the simple-create handler.
        Color.clear
          .contentShape(Rectangle())
          .onTapGesture { location in
            guard magnificationAnchor == nil else { return }
            let start = CalendarGridMove.dropStart(
              atY: location.y, hourHeight: hourHeight, duration: 60, snap: snapMinutes)
            createAt(day.date, start, 60)
          }
          .gesture(createGesture(for: day, dayIndex: dayIndex))

        // Drag-to-create preview block (only visible while dragging in this
        // column). Non-hit-testable so it never blocks gestures. Shows the
        // snapped start–end window in a small overlay so the user sees what
        // they'll get before they release.
        if let draft = createDraft, draft.dayIndex == dayIndex {
          let range = timelineScale.creation(from: draft.startY, to: draft.currentY)
          let startMin = range.lowerBound
          let span = range.count
          ZStack(alignment: .topLeading) {
            Rectangle()
              .fill(.tint.opacity(0.18))
              .overlay(
                RoundedRectangle(cornerRadius: CalendarWeekGridMetrics.eventCornerRadius)
                  .strokeBorder(.tint.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
              )
            if CGFloat(span) / 60 * hourHeight > 18 {
              Text(lorvexClockRangeLabel(startMinutes: startMin, endMinutes: startMin + span))
              .font(LorvexDesign.Typography.tertiaryText.weight(.medium))
              .foregroundStyle(.tint)
              .padding(.horizontal, LorvexDesign.Spacing.xs)
              .padding(.vertical, LorvexDesign.Spacing.hairline)
            }
          }
          .frame(height: CGFloat(span) / 60 * hourHeight)
          .offset(y: CGFloat(startMin) / 60 * hourHeight)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        }

        ForEach(day.timedBlocks.filter { $0.lane < maxDisplayedLanes }) { block in
          eventBlock(
            block,
            on: day,
            dayIndex: dayIndex,
            totalDays: totalDays,
            columnWidth: width, interactionWidth: geo.size.width)
        }

        ForEach(day.taskBlocks.filter { $0.lane < maxDisplayedLanes }) { block in
          taskBlock(
            block, on: day, dayIndex: dayIndex, totalDays: totalDays, columnWidth: width, interactionWidth: geo.size.width)
        }

        if hasWork {
          CalendarWorkSessionLayer(store: store, day: day.date, calendar: calendar,
            sessions: workSessions, hourHeight: hourHeight)
            .frame(width: geo.size.width - width)
            .offset(x: width)
            .zIndex(2)
        }

        if let target = timeDropTarget, target.dayIndex == dayIndex {
          Self.timeDropPreview(target, hourHeight: hourHeight)
        }

        overflowBadge(for: day)

        if isToday(day.date) {
          // Today's dot draws above every block, which rise to zIndex 2 while
          // selected or dragged, so one that spans the current time never
          // covers it; the line itself runs under them.
          TimelineView(.periodic(from: .now, by: 60)) { context in
            if let minutes = productClock.nowMinutes(at: context.date) {
              nowDot(minutes: minutes)
            }
          }
          .allowsHitTesting(false)
          .zIndex(3)
        }
      }
      // A task dragged from the all-day strip, another window, or any task row
      // starts at the minute under the pointer when it is dropped here.
      .onDrop(
        of: [.lorvexTask],
        delegate: TaskTimeDropDelegate(
          hourHeight: hourHeight, snapMinutes: snapMinutes,
          hover: { startMinute in
            let target = startMinute.map { minute in
              TimeDropTarget(dayIndex: dayIndex, startMinute: minute,
                ranges: taskDropPreview.ranges(startMinute: minute) { id in
                  CalendarTaskDropPreview.task(id: id, in: store)
                })
            }
            if target == nil, timeDropTarget?.dayIndex != dayIndex { return }
            if timeDropTarget != target { timeDropTarget = target }
          },
          drop: { startMinute, taskIDs in
            Task {
              await store.planTasks(
                ids: taskIDs, on: day.date, time: .start(startMinute), undoManager: undoManager)
            }
          }))
    }
    .frame(maxWidth: .infinity)
  }

  /// The mark of where a dragged task would start: a line across the column at
  /// the snapped minute, with that time at its leading edge.
  @ViewBuilder
  nonisolated static func timeDropPreview(_ target: TimeDropTarget, hourHeight: CGFloat) -> some View {
    if target.ranges.isEmpty {
      timeDropIndicator(startMinute: target.startMinute,
        label: lorvexClockTimeLabel(minutes: target.startMinute), hourHeight: hourHeight)
    } else {
      ForEach(Array(target.ranges.enumerated()), id: \.offset) { _, range in
        Rectangle().fill(.tint.opacity(0.12))
          .frame(height: CGFloat(range.count) / 60 * hourHeight)
          .offset(y: CGFloat(range.lowerBound) / 60 * hourHeight)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        timeDropIndicator(startMinute: range.lowerBound,
          label: lorvexClockRangeLabel(startMinutes: range.lowerBound, endMinutes: range.upperBound),
          hourHeight: hourHeight)
      }
    }
  }

  nonisolated private static func timeDropIndicator(
    startMinute: Int, label: String, hourHeight: CGFloat
  ) -> some View {
    ZStack(alignment: .topLeading) {
      Rectangle()
        .fill(.tint)
        .frame(height: 2)
      Text(label)
        .font(LorvexDesign.Typography.tertiaryText.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, LorvexDesign.Spacing.xs)
        .padding(.vertical, LorvexDesign.Spacing.hairline)
        .background(Capsule().fill(.tint))
        .padding(.leading, LorvexDesign.Spacing.xxs)
        .padding(.top, LorvexDesign.Spacing.xxs)
    }
    .offset(y: CGFloat(startMinute) / 60 * hourHeight - 1)
    .zIndex(2)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func overflowBadge(for day: CalendarGridDay) -> some View {
    let hidden = day.timedBlocks.filter { $0.lane >= maxDisplayedLanes }
    let hiddenTasks = day.taskBlocks.filter { $0.lane >= maxDisplayedLanes }
    if !hidden.isEmpty || !hiddenTasks.isEmpty {
      let earliestStart = (hidden.map(\.startMin) + hiddenTasks.map(\.startMin)).min() ?? 0
      let badgeY = CGFloat(earliestStart) / 60.0 * hourHeight
      Button {
        overflowPopoverDayID = day.id
      } label: {
        Text("+\(hidden.count + hiddenTasks.count)")
          .font(LorvexDesign.Typography.tertiaryText.weight(.semibold))
          .foregroundStyle(.white)
          .padding(.horizontal, LorvexDesign.Spacing.xs)
          .padding(.vertical, LorvexDesign.Spacing.xxs)
          .background(Capsule().fill(Color.secondary.opacity(0.75)))
      }
      .buttonStyle(.borderless)
      .frame(maxWidth: .infinity, alignment: .trailing)
      .padding(.trailing, LorvexDesign.Spacing.xxs)
      .offset(y: badgeY)
      .accessibilityLabel(
        String(
          localized: "calendar.overflow.more_events.a11y",
          defaultValue: "\(hidden.count + hiddenTasks.count) more events",
          table: "Localizable", bundle: LorvexL10n.bundle))
      .popover(
        isPresented: Binding(
          get: { overflowPopoverDayID == day.id },
          set: { if !$0 { overflowPopoverDayID = nil } }
        )
      ) {
        overflowPopover(blocks: hidden, taskBlocks: hiddenTasks)
      }
    }
  }

  private func overflowPopover(
    blocks: [CalendarGridTimedBlock], taskBlocks: [CalendarGridTaskBlock]
  ) -> some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
      Text(LocalizedStringResource("calendar.overflow.title", defaultValue: "Hidden events", table: "Localizable", bundle: LorvexL10n.bundle))
        .font(LorvexDesign.Typography.primaryEmphasis)
      ForEach(taskBlocks.sorted { $0.startMin < $1.startMin }) { block in
        Button {
          overflowPopoverDayID = nil
          openTask(block.task)
        } label: {
          HStack(spacing: LorvexDesign.Spacing.s) {
            Circle()
              .fill(LorvexDesign.Palette.accent)
              .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xxs) {
              Text(userContent: block.task.title)
                .font(LorvexDesign.Typography.secondaryText)
                .lineLimit(1)
              Text(lorvexClockRangeLabel(startMinutes: block.startMin, endMinutes: block.endMin))
                .font(LorvexDesign.Typography.tertiaryText)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: LorvexDesign.Spacing.s)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
          calendarTimedTaskAccessibilityLabel(
            title: block.task.title, startMinutes: block.startMin, endMinutes: block.endMin))
      }
      ForEach(blocks.sorted { $0.startMin < $1.startMin }) { block in
        Button {
          overflowPopoverDayID = nil
          selectEvent(block.event)
        } label: {
          HStack(spacing: LorvexDesign.Spacing.s) {
            Circle()
              .fill(eventColor(block.event))
              .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xxs) {
              Text(userContent: block.event.title)
                .font(LorvexDesign.Typography.secondaryText)
                .lineLimit(1)
              // The block's own time: its range, or for one day of an event
              // that runs past midnight its start or "Until 1:30 AM".
              Text(block.rangeLabel ?? block.timeLabel ?? "")
                .font(LorvexDesign.Typography.tertiaryText)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: LorvexDesign.Spacing.s)
            if block.event.editable {
              Image(systemName: "pencil")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!block.event.editable)
        .accessibilityLabel(calendarEventAccessibilityLabel(block.event))
      }
    }
    .padding(LorvexDesign.Spacing.m)
    .frame(width: 260, alignment: .leading)
  }

}
