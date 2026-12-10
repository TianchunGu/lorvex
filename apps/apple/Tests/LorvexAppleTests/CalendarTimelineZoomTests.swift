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
  @Test func precisionAndLimits() {
    #expect(CalendarTimelineScale().snapMinutes == 15)
    #expect(CalendarTimelineScale(hourHeight: 143).snapMinutes == 15)
    #expect(CalendarTimelineScale(hourHeight: 144).snapMinutes == 5)
    #expect(CalendarTimelineScale(hourHeight: 144).magnified(by: -0.1).snapMinutes == 15)
    #expect(CalendarTimelineScale(hourHeight: -100).hourHeight == 48)
    #expect(CalendarTimelineScale(hourHeight: 999).hourHeight == 240)
    #expect(CalendarTimelineScale(hourHeight: .nan).hourHeight == 48)
    #expect(CalendarTimelineScale().magnified(by: .infinity) == CalendarTimelineScale())
    var scale = CalendarTimelineScale()
    for _ in 0..<100 { scale = scale.magnified(by: 0.2) }
    #expect(scale.hourHeight == 240)
    for _ in 0..<100 { scale = scale.magnified(by: -0.2) }
    #expect(scale.hourHeight == 48)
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
    for height: CGFloat in [48, 96, 144, 192, 240] {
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

  @Test func pointerTimeStaysFixedAcrossContinuousZoom() {
    let anchor = CalendarTimelineZoomAnchor(offset: 280, pointerY: 200,
      viewportHeight: 500, hourHeight: 48)
    #expect(anchor.minute == 600)
    for height: CGFloat in [60, 96, 144, 240, 144, 96, 48] {
      let scale = CalendarTimelineScale(hourHeight: height)
      #expect(abs((anchor.offset(at: scale) + 200) / height * 60 - 600) < 0.0001)
    }
    let top = CalendarTimelineZoomAnchor(offset: 0, pointerY: 0,
      viewportHeight: 500, hourHeight: 48)
    #expect(top.offset(at: CalendarTimelineScale(hourHeight: 240)) == 0)
    let bottom = CalendarTimelineZoomAnchor(offset: 5260, pointerY: 500,
      viewportHeight: 500, hourHeight: 240)
    #expect(bottom.offset(at: CalendarTimelineScale()) == 652)
  }

  @MainActor @Test func zoomPlacementWaitsForLayoutAndNeverReanchorsToNow() {
    let tracker = CalendarTimeAxisTracker()
    let oldRequest = tracker.geometryChanged(to: .init(scrollableHeight: 652, offset: 280),
      anchorHour: 8, hourHeight: 48)!
    let scale = CalendarTimelineScale(hourHeight: 144)
    let anchor = CalendarTimelineZoomAnchor(offset: 280, pointerY: 200,
      viewportHeight: 500, hourHeight: 48)
    tracker.zoomed(to: scale, anchor: anchor)
    #expect(!tracker.stillWants(oldRequest))
    #expect(tracker.geometryChanged(to: .init(scrollableHeight: 652, offset: 280),
      anchorHour: 8, hourHeight: 144) == nil)
    let request = tracker.geometryChanged(to: .init(scrollableHeight: 2956, offset: 280),
      anchorHour: 8, hourHeight: 144)
    #expect(request?.offset == 1240)
    #expect(tracker.stillWants(request!))
    #expect(tracker.geometryChanged(to: .init(scrollableHeight: 2956, offset: 1240),
      anchorHour: 8, hourHeight: 144) == nil)
    #expect(tracker.anchorMoved(toHour: 11, hourHeight: 144) == nil)
  }
}
