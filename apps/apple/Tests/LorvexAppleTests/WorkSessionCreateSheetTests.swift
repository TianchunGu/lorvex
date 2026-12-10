import Foundation
import LorvexDomain
import Testing

@testable import LorvexApple

@Suite("Manual work defaults")
struct WorkSessionCreateSheetTests {
  @Test("Task details can cross midnight while the review stays inside its product day")
  func recentAndHistoricalRanges() throws {
    let zone = try #require(TimeZone(identifier: "Asia/Shanghai"))
    let now = try #require(SyncTimestamp.parse("2026-12-09T16:05:43Z")?.date)
    let recent = WorkSessionCreateSheet.defaultRange(day: nil, now: now, timeZone: zone)
    #expect(recent.duration == 1800)
    #expect(SyncTimestamp(date: recent.end).asString == "2026-12-09T16:05:00.000Z")
    let today = WorkSessionCreateSheet.defaultRange(day: "2026-12-10", now: now, timeZone: zone)
    #expect(today.duration == 300)
    #expect(today.end == recent.end)
    let past = WorkSessionCreateSheet.defaultRange(day: "2026-12-08", now: now, timeZone: zone)
    #expect(SyncTimestamp(date: past.start).asString == "2026-12-08T01:00:00.000Z")
    #expect(past.duration == 1800)
  }
}
