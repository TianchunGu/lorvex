import LorvexCore
import MCP

extension ToolRegistry {
  func workSessionsResult(arguments: [String: Value]) async throws -> CallTool.Result {
    let taskID = try StrictScalarArguments.optionalString(arguments["task_id"], field: "task_id")
    let limit = try StrictScalarArguments.int(arguments["limit"], field: "limit", default: 100)
    let offset = try StrictScalarArguments.int(arguments["offset"], field: "offset", default: 0)
    guard (1...500).contains(limit), offset >= 0 else {
      throw LorvexCoreError.validation(
        field: "limit", message: "Use limit 1...500 and a nonnegative offset")
    }
    return successResult(
      text: "Work intervals",
      value: try await coreBridge.workSessions(taskID: taskID, limit: limit, offset: offset))
  }

  func workSummaryResult(arguments: [String: Value]) async throws -> CallTool.Result {
    let date: String
    switch requiredTrimmedString(
      "date", from: arguments, message: "A day is required.", toolName: "get_work_summary")
    {
    case .value(let value): date = value
    case .error(let result): return result
    }
    return successResult(
      text: "Daily recorded work", value: try await coreBridge.workSummary(date: date))
  }

  func createWorkSessionResult(arguments: [String: Value]) async throws -> CallTool.Result {
    let task = try StrictScalarArguments.string(arguments["task_id"], field: "task_id", default: "")
    let start = try StrictScalarArguments.string(arguments["started_at"], field: "started_at", default: "")
    let end = try StrictScalarArguments.string(arguments["ended_at"], field: "ended_at", default: "")
    let allowOverlap = try StrictScalarArguments.bool(arguments["allow_overlap"], field: "allow_overlap", default: false)
    return successResult(text: "Recorded work interval", value: try await coreBridge.createWorkSession(
      taskID: task, start: start, end: end, allowOverlap: allowOverlap))
  }

  func updateWorkSessionResult(arguments: [String: Value]) async throws -> CallTool.Result {
    let id = try StrictScalarArguments.string(arguments["id"], field: "id", default: "")
    let start = try StrictScalarArguments.string(
      arguments["started_at"], field: "started_at", default: "")
    let end = try StrictScalarArguments.string(
      arguments["ended_at"], field: "ended_at", default: "")
    return successResult(
      text: "Corrected work interval",
      value: try await coreBridge.correctWorkSession(id: id, start: start, end: end))
  }

  func deleteWorkSessionResult(arguments: [String: Value]) async throws -> CallTool.Result {
    let id = try StrictScalarArguments.string(arguments["id"], field: "id", default: "")
    return successResult(
      text: "Removed work interval", value: try await coreBridge.removeWorkSession(id: id))
  }
}
