import Foundation

extension AppStore {
  @discardableResult
  func finishWorkIntervals(at instant: Date, requiresReview: Bool) async -> Bool {
    do {
      _ = try await core.interruptWorkSessions(at: instant, requiresReview: requiresReview)
      await reconcileAfterCommittedMutation(source: "work.lifecycle") {
        try await afterSelectedTaskMutation()
      }
      return true
    } catch {
      await presentUserFacingError(error)
      return false
    }
  }
}
