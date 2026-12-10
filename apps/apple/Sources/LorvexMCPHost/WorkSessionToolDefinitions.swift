enum WorkSessionToolDefinitions {
  static let all: [ToolDefinition] = [
    .read(122, WorkSessionToolCatalog.list) { try await $0.workSessionsResult(arguments: $1) },
    .read(123, WorkSessionToolCatalog.summary) { try await $0.workSummaryResult(arguments: $1) },
    .write(124, WorkSessionToolCatalog.update) {
      try await $0.updateWorkSessionResult(arguments: $1)
    },
    .write(125, WorkSessionToolCatalog.delete) {
      try await $0.deleteWorkSessionResult(arguments: $1)
    },
    .write(126, WorkSessionToolCatalog.create) {
      try await $0.createWorkSessionResult(arguments: $1)
    },
  ]
}
