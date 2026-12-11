import Foundation
import LorvexCore

/// Interval calculations use instants and an explicitly supplied product calendar.
enum WorkSessionIntervalMath {
  enum Edit: Sendable { case move, start, end, create }

  nonisolated static func startRange(_ interval: DateInterval, now: Date) -> ClosedRange<Date> {
    Date.distantPast...min(interval.end, now).addingTimeInterval(-60)
  }

  nonisolated static func endRange(_ interval: DateInterval, now: Date) -> ClosedRange<Date>? {
    let minimum = interval.start.addingTimeInterval(60)
    return minimum <= now ? minimum...now : nil
  }

  /// Clock controls edit the displayed date. Crossing midnight requires an
  /// explicit date or track edit, never an implicit extra day after a decrement.
  nonisolated static func settingEndpoint(
    _ value: Date, edit: Edit, interval: DateInterval, now: Date
  ) -> DateInterval {
    switch edit {
    case .start:
      guard startRange(interval, now: now).contains(value) else { return interval }
      return DateInterval(start: value, end: interval.end)
    case .end:
      guard endRange(interval, now: now)?.contains(value) == true else { return interval }
      return DateInterval(start: interval.start, end: value)
    default:
      return interval
    }
  }

  nonisolated static func defaultRange(
    day: String?, now: Date, timeZone: TimeZone, sessions: [LorvexWorkSession] = [],
    workStartMinute: Int = 540
  ) -> DateInterval {
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: timeZone)
    let minute = calendar.dateInterval(of: .minute, for: now)?.start ?? now
    let midnight = day.flatMap {
      PlannedDayBridge.displayDate(forLogicalDay: $0, timeZone: timeZone)
    } ?? calendar.startOfDay(for: minute)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight
    let today = calendar.isDate(midnight, inSameDayAs: minute)
    let lower = day == nil ? min(midnight, minute.addingTimeInterval(-1800)) : midnight
    let occupied = sessions.filter { $0.start < tomorrow && ($0.end ?? now) > lower }
    if today || day == nil {
      let recent = DateInterval(start: day == nil ? minute.addingTimeInterval(-1800)
        : max(midnight, minute.addingTimeInterval(-1800)), end: minute)
      guard occupied.contains(where: { $0.overlaps(start: recent.start, end: recent.end, now: now) }) else {
        return recent
      }
      // Walk the union backwards, including running intervals. Never propose work inside it.
      var right = minute
      for row in occupied.sorted(by: { ($0.end ?? now) > ($1.end ?? now) }) {
        let leftEnd = min(minute, row.end ?? now)
        if leftEnd < right { return DateInterval(start: max(lower, leftEnd), end: right) }
        right = min(right, max(lower, row.start))
      }
      return DateInterval(start: max(lower, right.addingTimeInterval(-1800)), end: right)
    }
    guard midnight < minute else { return DateInterval(start: minute, end: minute) }
    let morning = calendar.date(bySettingHour: workStartMinute / 60,
      minute: workStartMinute % 60, second: 0, of: midnight) ?? midnight
    let last = occupied.map { min(tomorrow, $0.end ?? now) }.max()
    let start = min(last ?? morning, min(tomorrow, minute))
    return DateInterval(start: start, end: min(start.addingTimeInterval(1800), tomorrow, minute))
  }

  nonisolated static func duration(_ minutes: Int, interval: DateInterval, now: Date) -> DateInterval {
    let length = Double(max(1, minutes)) * 60
    if abs(now.timeIntervalSince(interval.end)) <= 60 || interval.start.addingTimeInterval(length) > now {
      let end = min(interval.end, now)
      return DateInterval(start: end.addingTimeInterval(-length), end: end)
    }
    return DateInterval(start: interval.start, duration: length)
  }

  nonisolated static func snapped(_ date: Date, origin: Date, step: Int, edges: [Date], tolerance: TimeInterval) -> Date {
    if let edge = edges.min(by: { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }),
      abs(edge.timeIntervalSince(date)) <= tolerance { return edge }
    let seconds = Double(max(1, step)) * 60
    return origin.addingTimeInterval((date.timeIntervalSince(origin) / seconds).rounded() * seconds)
  }

  nonisolated static func adjusted(
    _ interval: DateInterval, edit: Edit, seconds: TimeInterval, origin: Date,
    bounds: ClosedRange<Date>, step: Int, edges: [Date], tolerance: TimeInterval
  ) -> DateInterval {
    let minimum = min(60.0, max(0, bounds.upperBound.timeIntervalSince(bounds.lowerBound)))
    func snap(_ date: Date) -> Date {
      snapped(date, origin: origin, step: step, edges: edges, tolerance: tolerance)
    }
    switch edit {
    case .move:
      let length = min(interval.duration, bounds.upperBound.timeIntervalSince(bounds.lowerBound))
      let raw = interval.start.addingTimeInterval(seconds)
      let snappedStart = snap(raw)
      let snappedEnd = snap(interval.end.addingTimeInterval(seconds)).addingTimeInterval(-length)
      let start = abs(snappedStart.timeIntervalSince(raw)) <= abs(snappedEnd.timeIntervalSince(raw))
        ? snappedStart : snappedEnd
      let clamped = max(bounds.lowerBound, min(start, bounds.upperBound.addingTimeInterval(-length)))
      return DateInterval(start: clamped, duration: max(0, length))
    case .start:
      let start = max(bounds.lowerBound,
        min(snap(interval.start.addingTimeInterval(seconds)), interval.end.addingTimeInterval(-minimum)))
      return DateInterval(start: start, end: interval.end)
    case .end:
      let end = min(bounds.upperBound,
        max(snap(interval.end.addingTimeInterval(seconds)), interval.start.addingTimeInterval(minimum)))
      return DateInterval(start: interval.start, end: max(interval.start, end))
    case .create:
      let anchor = max(bounds.lowerBound, min(interval.start, bounds.upperBound))
      let cursor = max(bounds.lowerBound, min(snap(interval.start.addingTimeInterval(seconds)), bounds.upperBound))
      let end = min(bounds.upperBound, max(anchor, cursor).addingTimeInterval(anchor == cursor ? minimum : 0))
      return DateInterval(start: min(anchor, cursor), end: end)
    }
  }

  nonisolated static func conflicts(_ interval: DateInterval, sessions: [LorvexWorkSession], now: Date) -> [LorvexWorkSession] {
    sessions.filter { $0.overlaps(start: interval.start, end: interval.end, now: now) }
  }

  nonisolated static func dayKey(_ date: Date, timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.calendar = LorvexDateFormatters.gregorianCalendar(timeZone: timeZone)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  nonisolated static func gridDay(_ day: Date, calendar: Calendar, timeZone: TimeZone) -> Date {
    let civil = LorvexDateFormatters.gregorianCalendar(timeZone: calendar.timeZone)
    let parts = civil.dateComponents([.year, .month, .day], from: day)
    return LorvexDateFormatters.gregorianCalendar(timeZone: timeZone).date(from: parts) ?? day
  }

  nonisolated static func gridInstant(day: Date, minute: Double, calendar: Calendar) -> Date {
    let count = max(0, min(1440, minute))
    if count == 1440 { return calendar.date(byAdding: .day, value: 1, to: day) ?? day }
    return calendar.date(bySettingHour: Int(count) / 60, minute: Int(count) % 60,
      second: Int((count - floor(count)) * 60), of: day) ?? day
  }

  nonisolated static func dropRange(day: Date, minute: Int, duration: Int, now: Date, calendar: Calendar) -> DateInterval? {
    let midnight = calendar.startOfDay(for: day)
    guard midnight < now, let next = calendar.date(byAdding: .day, value: 1, to: midnight) else { return nil }
    let proposed = gridInstant(day: midnight, minute: Double(minute), calendar: calendar)
    guard proposed <= now else { return nil }
    let end = min(proposed.addingTimeInterval(Double(max(1, duration)) * 60), next, now)
    let start = proposed == end ? max(midnight, end.addingTimeInterval(-Double(max(1, duration)) * 60)) : proposed
    guard end > start else { return nil }
    return DateInterval(start: start, end: end)
  }
}
