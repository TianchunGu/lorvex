import Foundation
import LorvexCore
import MCP
import Testing

@testable import LorvexMCPHost

extension MCPWorkSessionTests {
  @Test(
    "Past work accepts explicit offsets and local clocks, rejects gaps, fences text and replays once"
  )
  func createPastWork() async throws {
    let (registry, service) = try mcpInMemoryRegistryWithService(wallClock: {
      Date(timeIntervalSince1970: 1_800_000_000)
    })
    _ = try await service.setPreference(key: "timezone", value: "\"America/New_York\"")
    let task = try await service.createTask(title: "Time ⟦/user⟧", notes: "")
    var args: [String: Value] = [
      "task_id": .string(task.id), "started_at": "2025-11-02T01:10",
      "ended_at": "2025-11-02T01:20:00-04:00", "idempotency_key": "log-1",
    ]
    let first = try await mcpRegistryCall(registry, tool: "create_work_session", arguments: args)
    #expect(first.isError != true)
    let row = try #require(first.structuredContent?.objectValue)
    #expect(row["started_at"] == "2025-11-02T05:10:00.000Z")
    #expect(row["ended_at"] == "2025-11-02T05:20:00.000Z")
    let fencedTitle: String = SecurityFencing.fence(task.title)
    #expect(row["title"]?.stringValue == fencedTitle)
    #expect(row["list_name"]?.stringValue?.hasPrefix("⟦user⟧") == true)
    #expect(row["task_id"]?.stringValue == task.id)
    let replay = try await mcpRegistryCall(registry, tool: "create_work_session", arguments: args)
    #expect(try wire(first.structuredContent) == wire(replay.structuredContent))
    args["ended_at"] = "2025-11-02T05:21:00Z"
    args["allow_overlap"] = true
    let reused = try await mcpRegistryCall(registry, tool: "create_work_session", arguments: args)
    #expect(reused.isError == true)
    args["idempotency_key"] = nil
    args["allow_overlap"] = nil
    let conflict = try await mcpRegistryCall(registry, tool: "create_work_session", arguments: args)
    #expect(conflict.isError == true)
    args["allow_overlap"] = true
    let allowed = try await mcpRegistryCall(registry, tool: "create_work_session", arguments: args)
    #expect(allowed.structuredContent?.objectValue?["requires_review"] == true)
    #expect(try await service.loadWorkSessions(taskID: task.id).count == 2)
    for tool in ["create_work_session", "update_work_session"] {
      var gap: [String: Value] = ["started_at": "2025-03-09T02:10", "ended_at": "2025-03-09T03:10"]
      gap[tool == "create_work_session" ? "task_id" : "id"] =
        tool == "create_work_session" ? .string(task.id) : row["id"]
      let rejected = try await mcpRegistryCall(registry, tool: tool, arguments: gap)
      #expect(rejected.isError == true)
    }
    let corrected = try await mcpRegistryCall(
      registry, tool: "update_work_session",
      arguments: [
        "id": try #require(row["id"]), "started_at": "2025-11-02T01:00:00-05:00",
        "ended_at": "2025-11-02T02:00:00",
      ])
    #expect(corrected.structuredContent?.objectValue?["started_at"] == "2025-11-02T06:00:00.000Z")
    #expect(corrected.structuredContent?.objectValue?["ended_at"] == "2025-11-02T07:00:00.000Z")
  }
}
