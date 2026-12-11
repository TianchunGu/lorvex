import Foundation
import LorvexCore
import LorvexDomain
import Testing

@testable import LorvexApple

@Suite("Work interval editing")
struct WorkSessionIntervalTests {
  private func instant(_ text: String) -> Date { SyncTimestamp.parse(text)!.date }

  @Test("Defaults avoid occupied intervals in the product day", arguments: ["Asia/Shanghai", "Pacific/Kiritimati", "America/Los_Angeles"])
  func defaults(zoneName: String) async throws {
    let zone = try #require(TimeZone(identifier: zoneName))
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: zone)
    let day = try #require(PlannedDayBridge.displayDate(forLogicalDay: "2025-03-12", timeZone: zone))
    let now = day.addingTimeInterval(12 * 3600)
    let core = try SwiftLorvexCoreService.inMemory()
    let task = try await core.createTask(title: "Recorded", notes: "")
    let row = try await core.createWorkSession(taskID: task.id,
      startedAt: now.addingTimeInterval(-1800), endedAt: now.addingTimeInterval(-600))
    let empty = WorkSessionIntervalMath.defaultRange(day: "2025-03-12", now: now, timeZone: zone)
    #expect(empty.start == now.addingTimeInterval(-1800))
    let gap = WorkSessionIntervalMath.defaultRange(day: "2025-03-12", now: now, timeZone: zone, sessions: [row])
    #expect(gap.start == row.end)
    #expect(gap.end == now)
    #expect(WorkSessionIntervalMath.conflicts(gap, sessions: [row], now: now).isEmpty)
    let historical = WorkSessionIntervalMath.defaultRange(day: "2025-03-12",
      now: now.addingTimeInterval(86400), timeZone: zone, sessions: [row])
    #expect(historical.start == row.end)
    #expect(historical.duration == 1800)
    let morning = WorkSessionIntervalMath.defaultRange(day: "2025-03-12",
      now: now.addingTimeInterval(86400), timeZone: zone, workStartMinute: 510)
    #expect(calendar.component(.hour, from: morning.start) == 8)
    #expect(calendar.component(.minute, from: morning.start) == 30)
  }

  @Test("A running interval forces a prior free gap")
  func runningDefault() async throws {
    let core = try SwiftLorvexCoreService.inMemory()
    let task = try await core.createTask(title: "Running", notes: "")
    var row = try await core.createWorkSession(taskID: task.id,
      startedAt: instant("2025-03-12T10:00:00Z"), endedAt: instant("2025-03-12T11:00:00Z"))
    row.record.endedAt = nil
    let now = instant("2025-03-12T10:15:00Z")
    let range = WorkSessionIntervalMath.defaultRange(day: "2025-03-12", now: now, timeZone: .gmt, sessions: [row])
    #expect(range.end == row.start)
    #expect(range.duration > 0)
    #expect(WorkSessionIntervalMath.conflicts(range, sessions: [row], now: now).isEmpty)
  }

  @Test("Recent cross-midnight defaults also see yesterday's finished work")
  func recentMidnightConflict() async throws {
    let core = try SwiftLorvexCoreService.inMemory()
    let task = try await core.createTask(title: "Late work", notes: "")
    let row = try await core.createWorkSession(taskID: task.id,
      startedAt: instant("2025-03-12T23:40:00Z"), endedAt: instant("2025-03-12T23:58:00Z"))
    let now = instant("2025-03-13T00:05:00Z")
    let range = WorkSessionIntervalMath.defaultRange(day: nil, now: now, timeZone: .gmt, sessions: [row])
    #expect(range.start == row.end)
    #expect(range.end == now)
    #expect(WorkSessionIntervalMath.conflicts(range, sessions: [row], now: now).isEmpty)
  }

  @Test("Duration presets choose the end or start anchor without future work")
  func presets() {
    let now = instant("2025-03-12T12:00:00Z")
    let old = DateInterval(start: now.addingTimeInterval(-7200), duration: 1800)
    #expect(WorkSessionIntervalMath.duration(60, interval: old, now: now).start == old.start)
    let recent = DateInterval(start: now.addingTimeInterval(-1800), end: now)
    let expanded = WorkSessionIntervalMath.duration(120, interval: recent, now: now)
    #expect(expanded.end == now)
    #expect(expanded.duration == 7200)
    let overflow = WorkSessionIntervalMath.duration(180, interval: old, now: now)
    #expect(overflow.end == old.end)
    #expect(overflow.duration == 10800)
  }

  @Test("Five minute snapping, exact neighbour magnetism, and Option minute precision")
  func snapping() {
    let origin = instant("2025-03-12T00:00:00Z")
    let at = origin.addingTimeInterval(14 * 3600 + 24 * 60)
    let edge = at.addingTimeInterval(-60)
    #expect(WorkSessionIntervalMath.snapped(at, origin: origin, step: 5, edges: [], tolerance: 0)
      == origin.addingTimeInterval(14 * 3600 + 25 * 60))
    #expect(WorkSessionIntervalMath.snapped(at, origin: origin, step: 5, edges: [edge], tolerance: 120) == edge)
    #expect(WorkSessionIntervalMath.snapped(at, origin: origin, step: 1, edges: [], tolerance: 0) == at)
    #expect(WorkSessionIntervalMath.snapped(at.addingTimeInterval(600), origin: origin,
      step: 5, edges: [edge], tolerance: 120) != edge)
  }

  @Test("Clock decrements cannot turn a one-minute interval into a day")
  func endpointMinimum() {
    let start = instant("2025-03-12T09:00:00Z")
    let interval = DateInterval(start: start, duration: 60)
    let now = instant("2025-03-13T12:00:00Z")
    let range = WorkSessionIntervalMath.endRange(interval, now: now)
    #expect(range?.contains(interval.end.addingTimeInterval(-60)) == false)
    #expect(WorkSessionIntervalMath.settingEndpoint(start, edit: .end, interval: interval, now: now) == interval)
    #expect(WorkSessionIntervalMath.startRange(interval, now: now).contains(start.addingTimeInterval(60)) == false)
    #expect(WorkSessionIntervalMath.settingEndpoint(start.addingTimeInterval(60), edit: .start,
      interval: interval, now: now) == interval)
    let hour = DateInterval(start: start.addingTimeInterval(3600), duration: 3600)
    #expect(WorkSessionIntervalMath.settingEndpoint(start.addingTimeInterval(1800), edit: .end,
      interval: hour, now: now) == hour)
  }

  @MainActor
  @Test("Clock ranges disable future hours and leave valid minute adjustments available")
  func endpointClockRanges() throws {
    let now = instant("2025-03-12T12:34:30Z")
    let interval = DateInterval(start: instant("2025-03-12T09:00:00Z"), duration: 60)
    let range = try #require(WorkSessionIntervalMath.endRange(interval, now: now))
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: .gmt)
    let minutes = try #require(LorvexTimeChipPopover.allowedMinutes(for: range, on: interval.end, calendar: calendar))
    #expect(minutes == 541...754)
    #expect(!minutes.contains(755))
    #expect(!range.contains(interval.end.addingTimeInterval(-60)))
    #expect(range.contains(interval.end.addingTimeInterval(60)))
    #expect(WorkSessionIntervalMath.settingEndpoint(now.addingTimeInterval(60), edit: .end,
      interval: interval, now: now) == interval)
    let valid = WorkSessionIntervalMath.settingEndpoint(interval.end.addingTimeInterval(60), edit: .end,
      interval: interval, now: now)
    #expect(valid.duration == 120)
    let zero = DateInterval(start: now, duration: 0)
    #expect(WorkSessionIntervalMath.endRange(zero, now: now) == nil)
    #expect(WorkSessionIntervalMath.settingEndpoint(now, edit: .end, interval: zero, now: now) == zero)
  }

  @Test("Explicit cross-midnight endpoint edits retain their date")
  func endpointAcrossMidnight() {
    let interval = DateInterval(start: instant("2025-03-12T23:40:00Z"), end: instant("2025-03-13T00:20:00Z"))
    let end = instant("2025-03-13T00:19:00Z")
    let result = WorkSessionIntervalMath.settingEndpoint(end, edit: .end, interval: interval,
      now: instant("2025-03-13T12:00:00Z"))
    #expect(result.end == end)
    #expect(result.duration == 39 * 60)
    #expect(result.start == interval.start)
  }

  @Test("Creation anchors use the same edge magnet and minute step as the cursor")
  func creationAnchorSnapping() {
    let origin = instant("2025-03-12T00:00:00Z")
    let edge = origin.addingTimeInterval(14 * 3600 + 23 * 60)
    let at = edge.addingTimeInterval(60)
    for step in [1, 5] {
      let anchor = WorkSessionIntervalMath.snapped(at, origin: origin, step: step, edges: [edge], tolerance: 250)
      let result = WorkSessionIntervalMath.adjusted(DateInterval(start: anchor, duration: 0), edit: .create,
        seconds: 600, origin: origin, bounds: origin...origin.addingTimeInterval(86400),
        step: step, edges: [edge], tolerance: 250)
      #expect(result.start == edge)
    }
    #expect(WorkSessionIntervalMath.snapped(at, origin: origin, step: 1, edges: [], tolerance: 0) == at)
    #expect(WorkSessionIntervalMath.snapped(at, origin: origin, step: 5, edges: [], tolerance: 0)
      == origin.addingTimeInterval(14 * 3600 + 25 * 60))
  }

  @Test("Move keeps duration, resize stays positive, creation clamps now and midnight")
  func adjustment() throws {
    let origin = instant("2025-03-12T00:00:00Z")
    let now = origin.addingTimeInterval(12 * 3600)
    let old = DateInterval(start: now.addingTimeInterval(-1800), end: now)
    for mode in [WorkSessionIntervalMath.Edit.move, .start, .end] {
      let result = WorkSessionIntervalMath.adjusted(old, edit: mode, seconds: 7200,
        origin: origin, bounds: origin...now, step: 5, edges: [], tolerance: 0)
      #expect(result.end <= now)
      #expect(result.duration >= 60)
      if mode == .move { #expect(result.duration == old.duration) }
    }
    let selection = WorkSessionIntervalMath.adjusted(old, edit: .create, seconds: 7200,
      origin: origin, bounds: origin...now, step: 15, edges: [], tolerance: 0)
    #expect(selection.end == now)
    let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: zone)
    let late = instant("2025-03-12T15:45:00Z")
    let crossed = WorkSessionIntervalMath.duration(60, interval: DateInterval(start: late, duration: 900),
      now: instant("2025-03-13T12:00:00Z"))
    #expect(calendar.dateComponents([.day], from: calendar.startOfDay(for: crossed.start),
      to: calendar.startOfDay(for: crossed.end)).day == 1)
  }

  @Test("Grid civil labels convert to product instants, including DST midnight")
  func gridCoordinates() throws {
    let device = LorvexDateFormatters.gregorianCalendar(timeZone: .gmt)
    let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
    let label = instant("2025-03-12T00:00:00Z")
    let day = WorkSessionIntervalMath.gridDay(label, calendar: device, timeZone: zone)
    #expect(day == instant("2025-03-11T16:00:00Z"))
    let la = LorvexDateFormatters.gregorianCalendar(timeZone: try #require(TimeZone(identifier: "America/Los_Angeles")))
    let dst = instant("2025-03-09T08:00:00Z")
    #expect(WorkSessionIntervalMath.gridInstant(day: dst, minute: 1440, calendar: la)
      == instant("2025-03-10T07:00:00Z"))
  }

  @Test("Task drops truncate estimates at now and reject future targets")
  func drops() throws {
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: .gmt)
    let day = instant("2025-03-12T00:00:00Z")
    let now = day.addingTimeInterval(12 * 3600)
    let clipped = try #require(WorkSessionIntervalMath.dropRange(day: day, minute: 11 * 60 + 45,
      duration: 60, now: now, calendar: calendar))
    #expect(clipped.end == now)
    #expect(clipped.duration == 900)
    let atNow = try #require(WorkSessionIntervalMath.dropRange(day: day, minute: 720,
      duration: 30, now: now, calendar: calendar))
    #expect(atNow.duration == 1800)
    #expect(WorkSessionIntervalMath.dropRange(day: day, minute: 735, duration: 30, now: now, calendar: calendar) == nil)
    #expect(WorkSessionIntervalMath.dropRange(day: day.addingTimeInterval(86400), minute: 0,
      duration: 30, now: now, calendar: calendar) == nil)
  }
}
