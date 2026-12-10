import Foundation

/// A calendar date and a time of day with no zone attached.
public struct LocalWallTime: Equatable {
  let day: IsoDate.YMD
  let hour: Int
  let minute: Int
  let second: Int

  /// Parses `YYYY-MM-DDTHH:MM` or `YYYY-MM-DDTHH:MM:SS`; `nil` for anything
  /// else, including a value that carries an offset or a fraction.
  public init?(_ raw: String) {
    let parts = raw.split(separator: "T", omittingEmptySubsequences: false)
    guard parts.count == 2, let day = IsoDate.parse(String(parts[0])) else { return nil }
    let fields = parts[1].split(separator: ":", omittingEmptySubsequences: false)
    guard fields.count == 2 || fields.count == 3 else { return nil }
    var numbers: [Int] = []
    for field in fields {
      guard field.utf8.count == 2, field.utf8.allSatisfy({ (48...57).contains($0) }),
        let number = Int(field)
      else { return nil }
      numbers.append(number)
    }
    let second = numbers.count == 3 ? numbers[2] : 0
    guard (0...23).contains(numbers[0]), (0...59).contains(numbers[1]),
      (0...59).contains(second)
    else { return nil }
    self.day = day
    self.hour = numbers[0]
    self.minute = numbers[1]
    self.second = second
  }

  /// The instant at which a clock in `zone` reads this wall time: the
  /// earlier one when the reading occurs twice, `nil` when it never occurs.
  public func instant(in zone: TimeZone) -> Date? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    calendar.timeZone = zone
    var components = DateComponents()
    components.year = day.year
    components.month = day.month
    components.day = day.day
    components.hour = hour
    components.minute = minute
    components.second = second
    // `Calendar.date(from:)` returns the first of two repeated readings and
    // slides a skipped reading forward; only a result that reads back as the
    // requested wall time is that wall time.
    guard let candidate = calendar.date(from: components) else { return nil }
    let readBack = calendar.dateComponents(
      [.year, .month, .day, .hour, .minute, .second], from: candidate)
    guard readBack.year == day.year, readBack.month == day.month, readBack.day == day.day,
      readBack.hour == hour, readBack.minute == minute, readBack.second == second
    else { return nil }
    return candidate
  }
}
