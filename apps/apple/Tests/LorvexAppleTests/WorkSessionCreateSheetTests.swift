import Foundation
import LorvexDomain

@testable import LorvexCore
import Testing

@testable import LorvexApple

@Suite("Manual work defaults")
struct WorkSessionCreateSheetTests {
  @Test("Task search trims whitespace and matches folded titles and displayed list names")
  func searchMatchesVisibleNames() {
    let choices = [
      WorkSessionTaskChoice(id: "one", title: "Łódź Ørsted æther Đi chợ Işık أسماء", listID: "inbox", listName: "Inbox"),
      WorkSessionTaskChoice(id: "two", title: "Plan tomorrow", listID: "research", listName: "Études"),
      WorkSessionTaskChoice(id: "three", title: "Unrelated", listID: "custom", listName: "Research"),
    ]
    for query in ["lodz", "orsted", "aether", "di cho", "isik", "اسماء", "  收件箱\n", "inbox"] {
      #expect(WorkSessionCreateSheet.matchingChoices(choices, query: query, inboxName: "收件箱").map(\.id) == ["one"])
    }
    for query in ["etudes", "  ＴＯＭＯＲＲＯＷ  "] {
      #expect(WorkSessionCreateSheet.matchingChoices(choices, query: query, inboxName: "收件箱").map(\.id) == ["two"])
    }
    #expect(WorkSessionCreateSheet.matchingChoices(choices, query: " \n", inboxName: "收件箱") == choices)
    #expect(WorkSessionCreateSheet.matchingChoices(choices, query: "missing", inboxName: "收件箱").isEmpty)
    let renamed = WorkSessionTaskChoice(id: "renamed", title: "Task", listID: "inbox", listName: "Personal")
    #expect(WorkSessionCreateSheet.matchingChoices([renamed], query: "收件箱", inboxName: "收件箱").isEmpty)
    #expect(WorkSessionCreateSheet.matchingChoices([renamed], query: "personal", inboxName: "收件箱") == [renamed])
  }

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
