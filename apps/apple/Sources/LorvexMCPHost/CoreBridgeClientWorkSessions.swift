import Foundation
import LorvexCore
import LorvexDomain
import MCP

extension CoreBridgeClient {
  static func workSessionValue(_ session: LorvexWorkSession) throws -> Value {
    let data = Data(try canonicalizeJSON(session.record.jsonValue).utf8)
    guard case .object(var object) = anyValue(from: try JSONSerialization.jsonObject(with: data))
    else {
      throw LorvexCoreError.unsupportedOperation("Invalid work session response")
    }
    object["title"] = .string(session.taskTitle)
    object["requires_review"] = .bool(session.requiresReview)
    object["has_overlap"] = .bool(session.hasOverlap)
    object["seconds"] = .double(session.seconds(asOf: Date()))
    return .object(object)
  }

  func workSessions(taskID: String?, limit: Int, offset: Int) async throws -> Value {
    let records = try await service.loadWorkSessions(taskID: taskID)
    let page = Array(records.dropFirst(offset).prefix(limit))
    let next = offset + page.count
    return MCPPagination.object(
      domain: ["sessions": .array(try page.map(Self.workSessionValue))],
      totalMatching: records.count, returned: page.count, limit: limit, offset: offset,
      nextOffset: next < records.count ? next : nil, truncated: next < records.count)
  }

  func workSummary(date: String) async throws -> Value {
    let result = try await service.loadWorkSessionSummary(date: date)
    return .object([
      "date": .string(result.date), "total_seconds": .double(result.totalSeconds),
      "pending_review_count": .int(result.pendingReviewCount),
      "lists": .array(
        try result.lists.map { item in
          .object([
            "id": .string(item.id), "name": .string(item.name), "seconds": .double(item.seconds),
            "share": item.share.map(Value.double) ?? .null,
            "sessions": .array(try item.sessions.map(Self.workSessionValue)),
          ])
        }),
    ])
  }

  private func workSessionDates(start: String, end: String) async throws -> (Date, Date) {
    func absolute(_ raw: String) -> Date? {
      SyncTimestampFormat.canonicalizeRfc3339Instant(raw).flatMap(SyncTimestamp.parse)?.date
    }
    let from = absolute(start)
    let to = absolute(end)
    if let from, let to { return (from, to) }
    let name = try await service.getSessionContext().timezone
    guard let zone = Timezone.parseTimezoneName(name) else {
      throw LorvexCoreError.validation(field: "timezone", message: "Unknown product time zone.")
    }
    func local(_ raw: String, field: String) throws -> Date {
      guard let instant = LocalWallTime(raw)?.instant(in: zone) else {
        throw LorvexCoreError.validation(field: field,
          message: "Use RFC 3339 with Z or an offset, or a local YYYY-MM-DDTHH:MM[:SS] that exists in \(name).")
      }
      return instant
    }
    return (try from ?? local(start, field: "started_at"), try to ?? local(end, field: "ended_at"))
  }

  func createWorkSession(taskID: String, start: String, end: String, allowOverlap: Bool) async throws -> Value {
    let (from, to) = try await workSessionDates(start: start, end: end)
    return try Self.workSessionValue(await service.createWorkSession(
      taskID: taskID, startedAt: from, endedAt: to, allowOverlap: allowOverlap))
  }

  func correctWorkSession(id: String, start: String, end: String) async throws -> Value {
    let (startDate, endDate) = try await workSessionDates(start: start, end: end)
    return try Self.workSessionValue(
      await service.updateWorkSession(id: id, startedAt: startDate, endedAt: endDate))
  }

  func removeWorkSession(id: String) async throws -> Value {
    let removed = try await service.deleteWorkSession(id: id)
    guard case .object(var object) = try Self.workSessionValue(removed) else {
      throw LorvexCoreError.unsupportedOperation("Invalid work session response")
    }
    object["deleted"] = .bool(true)
    return .object(object)
  }
}
