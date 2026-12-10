import Foundation

public protocol LorvexWorkSessionServicing: Sendable {
  func loadWorkSessionTaskChoices() async throws -> [WorkSessionTaskChoice]
  func createWorkSession(taskID: String, startedAt: Date, endedAt: Date, allowOverlap: Bool)
    async throws -> LorvexWorkSession
  func loadWorkSessions(taskID: String?) async throws -> [LorvexWorkSession]
  func loadWorkSessionSummary(date: String) async throws -> WorkSessionDaySummary
  func updateWorkSession(id: String, startedAt: Date, endedAt: Date) async throws
    -> LorvexWorkSession
  func deleteWorkSession(id: String) async throws -> LorvexWorkSession
  func interruptWorkSessions(at: Date, requiresReview: Bool) async throws -> [LorvexWorkSession]
  func importWorkSessionBackup(_ history: WorkSessionBackup) async throws -> WorkSessionBackup
}

extension LorvexWorkSessionServicing {
  public func loadWorkSessionTaskChoices() async throws -> [WorkSessionTaskChoice] {
    throw LorvexCoreError.unsupportedOperation("loadWorkSessionTaskChoices")
  }

  public func createWorkSession(taskID: String, startedAt: Date, endedAt: Date) async throws
    -> LorvexWorkSession
  {
    try await createWorkSession(taskID: taskID, startedAt: startedAt, endedAt: endedAt, allowOverlap: false)
  }

  public func createWorkSession(taskID: String, startedAt: Date, endedAt: Date, allowOverlap: Bool)
    async throws -> LorvexWorkSession
  {
    throw LorvexCoreError.unsupportedOperation("createWorkSession")
  }

  public func importWorkSessionBackup(_ history: WorkSessionBackup) async throws
    -> WorkSessionBackup
  {
    throw LorvexCoreError.unsupportedOperation("importWorkSessionBackup")
  }
  public func loadWorkSessions(taskID: String?) async throws -> [LorvexWorkSession] {
    throw LorvexCoreError.unsupportedOperation("loadWorkSessions")
  }
  public func loadWorkSessionSummary(date: String) async throws -> WorkSessionDaySummary {
    throw LorvexCoreError.unsupportedOperation("loadWorkSessionSummary")
  }
  public func updateWorkSession(id: String, startedAt: Date, endedAt: Date) async throws
    -> LorvexWorkSession
  {
    throw LorvexCoreError.unsupportedOperation("updateWorkSession")
  }
  public func deleteWorkSession(id: String) async throws -> LorvexWorkSession {
    throw LorvexCoreError.unsupportedOperation("deleteWorkSession")
  }
  public func interruptWorkSessions(at: Date, requiresReview: Bool) async throws
    -> [LorvexWorkSession]
  {
    throw LorvexCoreError.unsupportedOperation("interruptWorkSessions")
  }
}
