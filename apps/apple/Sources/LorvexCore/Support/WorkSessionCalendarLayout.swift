import Foundation

public struct WorkSessionCalendarBlock: Identifiable, Sendable {
  public var session: LorvexWorkSession
  public var startMinute: Double
  public var endMinute: Double
  public var seconds: TimeInterval
  public var lane: Int
  public var laneCount: Int
  public var id: String { session.id }
}

public enum WorkSessionCalendarLayout {
  public static func blocks(
    on day: Date, calendar: Calendar, sessions: [LorvexWorkSession], now: Date
  ) -> [WorkSessionCalendarBlock] {
    let start = calendar.startOfDay(for: day)
    guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
    func minute(_ date: Date) -> Double {
      let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
      return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
    }
    var result: [WorkSessionCalendarBlock] = []
    var laneEnds: [Date] = []
    for session in sessions.sorted(by: {
      $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start
    }) {
      let left = max(session.start, start)
      let right = min(session.end ?? now, end)
      guard right > left, session.start < end, (session.end ?? now) > start else { continue }
      let lane = laneEnds.firstIndex(where: { $0 <= left }) ?? laneEnds.count
      if lane == laneEnds.count { laneEnds.append(right) } else { laneEnds[lane] = right }
      let first = left == start ? 0 : minute(left)
      let last = right == end ? 1440 : minute(right)
      result.append(
        WorkSessionCalendarBlock(
          session: session, startMinute: first,
          endMinute: max(first, last), seconds: max(0, right.timeIntervalSince(left)), lane: lane,
          laneCount: 1))
    }
    for index in result.indices { result[index].laneCount = max(1, laneEnds.count) }
    return result
  }
}
