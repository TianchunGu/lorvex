import MCP

enum WorkSessionToolCatalog {
  private static func schema(properties: [String: Value], required: [String], write: Bool) -> Value
  {
    var fields = properties
    if write { fields[IdempotencyKeySchema.propertyName] = IdempotencyKeySchema.property }
    return .object([
      "type": .string("object"), "properties": .object(fields),
      "required": .array(required.map(Value.string)),
    ])
  }

  static let list = Tool(
    name: "list_work_sessions", title: "Read Task Work Intervals",
    description:
      "Read actual work intervals, optionally for a task. Returns chronological records with stable ids, UTC start/end, captured project/list, provisional duration, and review/overlap flags. Historical tasks without intervals have no invented duration. Pending records are visible but excluded from summaries.",
    inputSchema: schema(
      properties: [
        "task_id": .object(["type": .string("string")]),
        "limit": .object([
          "type": .string("integer"), "minimum": .int(1), "maximum": .int(500),
          "default": .int(100),
        ]),
        "offset": .object(["type": .string("integer"), "minimum": .int(0), "default": .int(0)]),
      ], required: [], write: false),
    annotations: .init(
      readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false))
  static let summary = Tool(
    name: "get_work_summary", title: "Read Daily Work by List",
    description:
      "Read actual work time for a YYYY-MM-DD day in the user's configured time zone, grouped by the list captured when each interval started. Includes unfinished tasks; splits midnight intervals and excludes pending/conflicting intervals. Shares are of recorded time, not an attention score.",
    inputSchema: schema(
      properties: ["date": .object(["type": .string("string")])], required: ["date"], write: false),
    annotations: .init(
      readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false))
  static let create = Tool(
    name: "create_work_session", title: "Record Past Work",
    description:
      "Add a finished interval to an existing task of any status without changing the task. Use RFC 3339 with Z or an offset, or local YYYY-MM-DDTHH:MM[:SS] in the configured timezone. End must follow start and cannot be in the future. Overlaps are rejected unless allow_overlap is true; conflicting intervals are excluded from totals until resolved.",
    inputSchema: schema(
      properties: [
        "task_id": .object(["type": .string("string")]),
        "started_at": .object(["type": .string("string")]),
        "ended_at": .object(["type": .string("string")]),
        "allow_overlap": .object(["type": .string("boolean"), "default": .bool(false)]),
      ], required: ["task_id", "started_at", "ended_at"], write: true),
    annotations: .init(
      readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false))

  static let update = Tool(
    name: "update_work_session", title: "Correct a Work Interval",
    description:
      "Correct and confirm a work interval using RFC 3339 with Z or an offset, or local YYYY-MM-DDTHH:MM[:SS] in the configured timezone. End must be at/after start and cannot be in the future. Correcting a running interval pauses its task. Overlapping records remain marked for review until their times no longer overlap. Returns the full updated record.",
    inputSchema: schema(
      properties: [
        "id": .object(["type": .string("string")]),
        "started_at": .object(["type": .string("string")]),
        "ended_at": .object(["type": .string("string")]),
      ],
      required: ["id", "started_at", "ended_at"], write: true),
    annotations: .init(
      readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false))
  static let delete = Tool(
    name: "delete_work_session", title: "Delete a Mistaken Work Interval",
    description:
      "Delete a mistaken work interval through the normal synced tombstone and audit path. Deleting a running interval pauses its task. Returns the removed full record with deleted=true.",
    inputSchema: schema(
      properties: ["id": .object(["type": .string("string")])], required: ["id"], write: true),
    annotations: .init(
      readOnlyHint: false, destructiveHint: true, idempotentHint: true, openWorldHint: false))
}
