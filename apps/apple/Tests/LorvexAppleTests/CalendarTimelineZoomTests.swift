import AppKit
import LorvexCore
import SwiftUI
import Testing

@testable import LorvexApple

@Suite struct CalendarTimelineZoomTests {
  @MainActor @Test func magnificationIsScopedAndNeverTakesMouseHitTests() {
    let viewport = CalendarTimelineMagnification.Viewport(frame: CGRect(x: 0, y: 0, width: 300, height: 500))
    var deltas: [CGFloat] = []
    viewport.magnify = { delta, _, _, _ in deltas.append(delta) }
    #expect(viewport.hitTest(CGPoint(x: 100, y: 100)) == nil)
    #expect(!viewport.receive(delta: 0.1, phase: .began, at: CGPoint(x: -10, y: 100)))
    #expect(deltas.isEmpty)
    #expect(viewport.receive(delta: 0.1, phase: .began, at: CGPoint(x: 100, y: 100)))
    #expect(viewport.receive(delta: 0.2, phase: .changed, at: CGPoint(x: 100, y: 200)))
    #expect(viewport.receive(delta: 0, phase: .ended, at: CGPoint(x: -10, y: 200)))
    #expect(!viewport.receive(delta: 0.1, phase: .began, at: CGPoint(x: -10, y: 100)))
    #expect(deltas == [0.1, 0.2, 0])
    #expect(viewport.receive(delta: 0.1, phase: [], at: CGPoint(x: 100, y: 100)))
    #expect(!viewport.receive(delta: 0.1, phase: .began, at: CGPoint(x: -10, y: 100)))
  }
  @Test func twoPrecisionsHaveEqualTwelvePointSlots() {
    for precision in CalendarTimelineScale.Precision.allCases {
      let scale = CalendarTimelineScale(precision: precision)
      #expect(scale.hourHeight * CGFloat(scale.snapMinutes) / 60 == 12)
    }
    #expect(CalendarTimelineScale().hourHeight == 48)
    #expect(CalendarTimelineScale().snapMinutes == 15)
    #expect(CalendarTimelineScale(precision: .fine).hourHeight == 144)
    #expect(CalendarTimelineScale(precision: .fine).snapMinutes == 5)
    for height: CGFloat in [-100, 0, 48, 96, 143, .nan, .infinity] {
      #expect(CalendarTimelineScale(hourHeight: height).precision == .overview)
    }
    #expect(CalendarTimelineScale(hourHeight: 999).hourHeight == 144)
  }

  @Test func thresholdLocksOnceIncludingSameDirectionBoundary() {
    var pinch = CalendarTimelinePinch()
    #expect(pinch.update(delta: 0.06, current: .overview) == nil)
    #expect(pinch.update(delta: 0.05, current: .overview) == nil)
    #expect(pinch.update(delta: 0.02, current: .overview) == .fine)
    #expect(pinch.update(delta: -1, current: .fine) == nil)
    #expect(pinch.isLocked)
    pinch = CalendarTimelinePinch()
    #expect(pinch.update(delta: -0.13, current: .fine) == .overview)
    #expect(pinch.update(delta: 0.5, current: .overview) == nil)
    for precision in CalendarTimelineScale.Precision.allCases {
      pinch = CalendarTimelinePinch()
      let outward: CGFloat = precision == .fine ? 0.13 : -0.13
      #expect(pinch.update(delta: outward, current: precision) == nil)
      #expect(pinch.isLocked)
      #expect(pinch.update(delta: -outward * 3, current: precision) == nil)
    }
  }

  @Test func resistanceIsBoundedAndMotionAndDragAware() {
    for delta: CGFloat in [-100, -0.11, 0, 0.11, 100, .nan, .infinity] {
      var pinch = CalendarTimelinePinch()
      _ = pinch.update(delta: delta, current: .overview)
      #expect(abs(pinch.stretch(reduceMotion: false) - 1) <= CalendarTimelinePinch.maximumStretch)
      #expect(pinch.stretch(reduceMotion: true) == 1)
    }
    var pinch = CalendarTimelinePinch()
    _ = pinch.update(delta: 0.08, current: .overview)
    #expect(pinch.stretch(reduceMotion: false) > 1)
    #expect(pinch.update(delta: 0.08, current: .overview, blocked: true) == nil)
    #expect(pinch.stretch(reduceMotion: false) == 1)
    #expect(pinch.update(delta: 0.5, current: .overview, blocked: false) == nil)
    pinch = CalendarTimelinePinch()
    #expect(pinch.cumulative == 0)
    #expect(!pinch.isLocked)
  }

  @MainActor @Test func persistenceAndPreviewOverride() throws {
    let domain = "CalendarTimelineZoomTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let settings = AppSettingsStore(defaults: defaults, environment: [:])
    #expect(settings.timelinePrecision == .overview)
    settings.timelinePrecision = .fine
    #expect(AppSettingsStore(defaults: defaults, environment: [:]).timelinePrecision == .fine)
    #expect(CalendarTimelineScale.resolved(precision: settings.timelinePrecision, arguments: []).hourHeight == 144)
    #expect(CalendarTimelineScale.resolved(precision: .overview,
      arguments: ["-uiPreviewTimelineHourHeight", "144"]).precision == .overview)
    #if DEBUG
    #expect(CalendarTimelineScale.resolved(precision: .overview,
      arguments: ["--ui-preview", "-uiPreviewTimelineHourHeight", "144"]).precision == .fine)
    #expect(CalendarTimelineScale.resolved(precision: .fine,
      arguments: ["--ui-preview", "-uiPreviewTimelineHourHeight", "48"]).precision == .overview)
    for suffix in [[], ["bad"], ["nan"]] {
      #expect(CalendarTimelineScale.resolved(precision: .overview,
        arguments: ["--ui-preview", "-uiPreviewTimelineHourHeight"] + suffix).precision == .overview)
    }
    #endif
    #expect(defaults.string(forKey: AppSettingsStore.Key.timelinePrecision) == "fine")
    settings.timelinePrecision = .overview
    #expect(AppSettingsStore(defaults: defaults, environment: [:]).timelinePrecision == .overview)
    defaults.set("unknown", forKey: AppSettingsStore.Key.timelinePrecision)
    #expect(AppSettingsStore(defaults: defaults, environment: [:]).timelinePrecision == .overview)
  }

  @Test func creationPreviewAndCommitShareFineTimesAndMinimumLength() {
    let scale = CalendarTimelineScale(hourHeight: 144)
    let start: CGFloat = 545 * 144 / 60
    let end: CGFloat = 575 * 144 / 60
    #expect(scale.creation(from: start, to: end) == 545..<575)
    #expect(scale.creation(from: end, to: start) == 545..<575)
    #expect(scale.creation(from: start, to: start + 12) == 545..<560)
    #expect(scale.creation(from: 3455, to: 3600) == 1425..<1440)
    #expect(scale.creation(from: -100, to: 12) == 0..<15)
    #expect(CalendarTimelineScale().creation(from: 437, to: 460) == 540..<585)
    #expect(CalendarTimelineScale().creation(from: 437, to: 443) == 540..<600)
  }

  @Test func allOperationPathsUseFiveMinutePrecision() {
    let height: CGFloat = 144
    #expect(CalendarGridMove.dropStart(atY: 1308, hourHeight: height, duration: 0, snap: 5) == 545)
    let landing = CalendarGridMove.landing(startMinute: 540, duration: 30,
      translation: CGSize(width: 0, height: 12), hourHeight: height,
      columnWidth: 100, dayIndex: 0, dayCount: 1, snap: 5)
    #expect(landing.startMinute == 545)
    #expect(CalendarGridMove.resized(540..<570, edge: .start,
      translationHeight: 12, hourHeight: height, snap: 5) == 545..<570)
    #expect(CalendarGridMove.resized(540..<570, edge: .end,
      translationHeight: 12, hourHeight: height, snap: 5) == 540..<575)
    let draft = CalendarWeekGridView.RescheduleDraft(blockID: "event", kind: .move,
      translation: CGSize(width: 0, height: 14), columnWidth: 100)
    #expect(draft.landedTime(of: 540..<570, hourHeight: height, minimumLength: 15, snap: 5)
      == 545..<575)
    let preview = CalendarBlockMovePreview(draft: draft, time: 540..<570,
      hourHeight: height, snap: 5)
    #expect(preview.move.height == 12)
    let resize = CalendarWeekGridView.RescheduleDraft(blockID: "task", kind: .resize,
      translation: CGSize(width: 0, height: -48), columnWidth: 100)
    #expect(resize.landedTime(of: 540..<570, hourHeight: height, minimumLength: 15, snap: 5)
      == 540..<555)
    #expect(resize.landedTime(of: 540..<570, hourHeight: height, minimumLength: 20, snap: 5)
      == 540..<560)
    let resizedPreview = CalendarBlockMovePreview(draft: resize, time: 540..<570,
      hourHeight: height, snap: 5, minimumLength: 15)
    #expect(resizedPreview.resizeBottom == -36)
  }

  @MainActor @Test func taskDropPreviewMatchesStoredDurationAndMidnightClamping() {
    let short = LorvexTask(id: "short", title: "Short", notes: "", priority: .p2,
      status: .open, dueDate: nil, plannedDate: Date(timeIntervalSince1970: 0), plannedTime: 540..<570,
      estimatedMinutes: 120, tags: [])
    let long = LorvexTask(id: "long", title: "Long", notes: "", priority: .p2,
      status: .open, dueDate: nil, plannedDate: nil, plannedTime: nil,
      estimatedMinutes: 60, tags: [])
    let tasks = [short.id: short, long.id: long]
    #expect(CalendarTaskDropPreview.ranges(startMinute: 545, taskIDs: ["short"], resolve: { tasks[$0] })
      == [545..<575])
    #expect(CalendarTaskDropPreview.ranges(startMinute: 1435, taskIDs: ["long"], resolve: { tasks[$0] })
      == [1380..<1440])
    #expect(CalendarTaskDropPreview.ranges(startMinute: 545, taskIDs: ["short", "long", "short"],
      resolve: { tasks[$0] }) == [545..<575, 575..<635])
    #expect(CalendarTaskDropPreview.ranges(startMinute: 545, taskIDs: ["unknown"],
      resolve: { tasks[$0] }).isEmpty)
  }

  @MainActor @Test func taskDropPreviewResolvesTasksOnlyLoadedInTheCalendarRail() throws {
    let store = AppStore(core: try makeInMemoryCore())
    let task = LorvexTask(id: "unplanned", title: "From the calendar rail", notes: "", priority: .p2,
      status: .open, dueDate: nil, plannedDate: nil, plannedTime: nil,
      estimatedMinutes: 30, tags: [])
    store.calendarStorage.unplanned.tasks = [task]
    #expect(store.todayTask(id: task.id) == nil)
    #expect(!store.scheduledTasks.contains { $0.id == task.id })
    let ranges = CalendarTaskDropPreview.ranges(startMinute: 545, taskIDs: [task.id]) {
      CalendarTaskDropPreview.task(id: $0, in: store)
    }
    #expect(ranges == [545..<575])
    #expect(CalendarTaskDropPreview.task(id: "unknown", in: store) == nil)
  }

  @MainActor @Test func missingOrMalformedTaskDataIsReadOnlyOncePerPasteboardChange() throws {
    let task = LorvexTask(id: "task", title: "Task", notes: "", priority: .p2,
      status: .open, dueDate: nil, plannedDate: nil, plannedTime: nil,
      estimatedMinutes: 30, tags: [])
    let data = try JSONEncoder().encode(LorvexTaskRef(id: task.id, title: task.title))
    for missingData: Data? in [nil, Data("not-json".utf8)] {
      let preview = CalendarTaskDropPreview()
      var reads = 0
      for minute in 545...550 {
        let ranges = preview.ranges(startMinute: minute, changeCount: 1,
          readTaskData: { reads += 1; return missingData }, resolve: { _ in task })
        #expect(ranges.isEmpty)
      }
      #expect(reads == 1)
      let ranges = preview.ranges(startMinute: 545, changeCount: 2,
        readTaskData: { reads += 1; return data }, resolve: { _ in task })
      #expect(ranges == [545..<575])
      #expect(reads == 2)
      #expect(preview.ranges(startMinute: 550, changeCount: 2,
        readTaskData: { reads += 1; return nil }, resolve: { _ in task }) == [550..<580])
      #expect(reads == 2)
      #expect(preview.ranges(startMinute: 545, changeCount: 3,
        readTaskData: { reads += 1; return nil }, resolve: { _ in task }).isEmpty)
      #expect(reads == 3)
    }
  }

  @MainActor @Test func unknownTaskStillDrawsItsStartLineWithoutADurationBlock() throws {
    let ranges = CalendarTaskDropPreview.ranges(startMinute: 545, taskIDs: ["unknown"], resolve: { _ in nil })
    let target = CalendarWeekGridView.TimeDropTarget(dayIndex: 0, startMinute: 545, ranges: ranges)
    #expect(target.ranges.isEmpty)
    #expect(target.startMinute == 545)
    let renderer = ImageRenderer(content: ZStack(alignment: .topLeading) {
      CalendarWeekGridView.timeDropPreview(target, hourHeight: 60)
    }.frame(width: 200, height: 650, alignment: .topLeading).tint(.blue))
    renderer.scale = 1
    let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    let covered = (0..<bitmap.pixelsHigh).filter {
      (bitmap.colorAt(x: 190, y: $0)?.alphaComponent ?? 0) > 0.01
    }
    #expect(covered == [544, 545], "Only the two-point start line should cover the trailing edge")
    if let directory = ProcessInfo.processInfo.environment["LORVEX_CALENDAR_DROP_CAPTURE_DIR"] {
      let destination = URL(fileURLWithPath: directory, isDirectory: true)
      try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
      try #require(bitmap.representation(using: .png, properties: [:]))
        .write(to: destination.appendingPathComponent("unknown-task-start-line.png"))
    }
  }

  @Test func existingOffsetsSurviveMovesAndZooming() {
    for height: CGFloat in [48, 144] {
      let scale = CalendarTimelineScale(hourHeight: height)
      let original = 547..<581
      let noMove = CalendarGridMove.landing(startMinute: original.lowerBound, duration: original.count,
        translation: .zero, hourHeight: height, columnWidth: 100, dayIndex: 0, dayCount: 1,
        snap: scale.snapMinutes)
      #expect(noMove.startMinute == 547)
      #expect(noMove.isUnchanged)
      let moved = CalendarGridMove.landing(startMinute: 547, duration: 34,
        translation: CGSize(width: 0, height: height / 4), hourHeight: height,
        columnWidth: 100, dayIndex: 0, dayCount: 1, snap: scale.snapMinutes)
      #expect(moved.startMinute == 562)
      #expect(CalendarGridMove.minute(atY: height * 24, hourHeight: height) == 1439)
    }
  }

  @Test func pointerTimeStaysFixedAcrossPrecisionChanges() {
    let anchor = CalendarTimelineZoomAnchor(offset: 280, pointerY: 200,
      viewportHeight: 500, hourHeight: 48)
    #expect(anchor.minute == 600)
    for height: CGFloat in [144, 48, 144, 48] {
      let scale = CalendarTimelineScale(hourHeight: height)
      #expect(abs((anchor.offset(at: scale) + 200) / height * 60 - 600) < 0.0001)
    }
    let top = CalendarTimelineZoomAnchor(offset: 0, pointerY: 0,
      viewportHeight: 500, hourHeight: 48)
    #expect(top.offset(at: CalendarTimelineScale(hourHeight: 144)) == 0)
    let bottom = CalendarTimelineZoomAnchor(offset: 2956, pointerY: 500,
      viewportHeight: 500, hourHeight: 144)
    #expect(bottom.offset(at: CalendarTimelineScale()) == 652)
  }

  @MainActor @Test func nativeViewportPlacesHeightAndOffsetSynchronously() throws {
    let view = CalendarTimelineNativeScrollView(frame: CGRect(x: 0, y: 0, width: 700, height: 500))
    let marker = NSView()
    func update(_ precision: CalendarTimelineScale.Precision, anchor: CalendarTimelineZoomAnchor? = nil,
      signature: String = "week", hour: Int = 8) {
      let scale = CalendarTimelineScale(precision: precision)
      view.update(content: AnyView(ZStack(alignment: .topLeading) {
        Color.clear
        TimelinePositionProbe(marker: marker).frame(width: 20, height: 20)
          .offset(y: 10 * scale.hourHeight)
      }.frame(height: scale.hourHeight * 24)),
        scale: scale, anchorHour: hour, signature: signature, anchor: anchor)
      view.layoutSubtreeIfNeeded()
    }
    update(.overview)
    let clipHeight = view.contentView.bounds.height
    #expect(clipHeight == 500)
    #expect(view.contentView.bounds.minY == 384)
    view.contentView.scroll(to: CGPoint(x: 0, y: 280))
    let pointer = try #require(view.anchor(pointerY: 200))
    #expect(pointer.minute == 600)
    update(.fine, anchor: pointer)
    #expect(view.documentView?.frame.height == 3456)
    #expect(view.contentView.bounds.minY == 1240)
    let markerRect = marker.convert(marker.bounds, to: view.documentView)
    #expect(markerRect.minY == 1440)
    // No run-loop turn or geometry callback is needed for either assertion.
    update(.fine, hour: 11)
    #expect(view.contentView.bounds.minY == 1240)
    let center = try #require(view.anchor())
    update(.overview)
    #expect(view.documentView?.frame.height == 1152)
    #expect(view.contentView.bounds.minY == center.offset(at: CalendarTimelineScale()))
    update(.fine, signature: "nextWeek", hour: 7)
    update(.fine, signature: "anotherWeek", hour: 7)
    #expect(view.contentView.bounds.minY == CGFloat(7 * 144))
  }

  @MainActor @Test func nativeViewportClampsEdgesAndResizesWithoutChangingColumns() throws {
    let view = CalendarTimelineNativeScrollView(frame: CGRect(x: 0, y: 0, width: 700, height: 500))
    func update(_ precision: CalendarTimelineScale.Precision, anchor: CalendarTimelineZoomAnchor? = nil) {
      let scale = CalendarTimelineScale(precision: precision)
      view.update(content: AnyView(Color.clear), scale: scale, anchorHour: 0, signature: "day", anchor: anchor)
    }
    update(.fine)
    view.contentView.scroll(to: CGPoint(x: 0, y: 2956))
    update(.overview, anchor: view.anchor(pointerY: 500))
    #expect(view.contentView.bounds.minY == 652)
    #expect(view.documentView?.frame.width == 700)
    view.setFrameSize(CGSize(width: 500, height: 600))
    view.layoutSubtreeIfNeeded()
    #expect(view.documentView?.frame.width == 500)
    #expect(view.contentView.bounds.minY <= 552)
    view.contentView.scroll(to: .zero)
    update(.fine, anchor: view.anchor(pointerY: 0))
    #expect(view.contentView.bounds.minY == 0)
    #expect(view.documentView?.frame.width == 500)
    #expect(CalendarTimelineGridLines.opacity(at: 0) > CalendarTimelineGridLines.opacity(at: 30))
    #expect(CalendarTimelineGridLines.opacity(at: 30) > CalendarTimelineGridLines.opacity(at: 5))
  }
  @MainActor @Test func canvasDrawsBothPrecisionsWithAlignedColumnsAndQuietSubdivisions() throws {
    for precision in CalendarTimelineScale.Precision.allCases {
      let scale = CalendarTimelineScale(precision: precision)
      let renderer = ImageRenderer(content:
        CalendarTimelineGridLines(scale: scale, gutterWidth: 50, dayCount: 2)
          .frame(width: 250, height: scale.hourHeight * 24)
          .background(Color.white).environment(\.displayScale, 1).environment(\.colorScheme, .light))
      renderer.scale = 1
      let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
      func brightness(_ x: Int, _ y: Int) throws -> CGFloat {
        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
        return (color.redComponent + color.greenComponent + color.blueComponent) / 3
      }
      let hour = Int(scale.hourHeight)
      let step = Int(scale.hourHeight * CGFloat(scale.snapMinutes) / 60)
      #expect(try brightness(100, hour) < brightness(100, hour / 2))
      #expect(try brightness(100, hour / 2) < brightness(100, step))
      #expect(try abs(brightness(25, hour) - brightness(25, 1)) < 0.0001)
      #expect(try brightness(149, 1) < brightness(148, 1))
      #expect(try brightness(249, 1) < brightness(248, 1))
    }
  }

}

private struct TimelinePositionProbe: NSViewRepresentable {
  let marker: NSView
  func makeNSView(context: Context) -> NSView { marker }
  func updateNSView(_ nsView: NSView, context: Context) {}
}
