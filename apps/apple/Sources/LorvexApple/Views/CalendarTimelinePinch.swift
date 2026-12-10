import Foundation

/// One gesture can make one decision, even after reversing direction or hitting
/// the already-selected boundary. Visual resistance never changes layout.
struct CalendarTimelinePinch {
  static let threshold: CGFloat = 0.12
  static let maximumStretch: CGFloat = 0.025
  private(set) var cumulative: CGFloat = 0
  private(set) var isLocked = false
  private(set) var isBlocked = false

  mutating func update(delta: CGFloat, current: CalendarTimelineScale.Precision,
    blocked: Bool = false
  ) -> CalendarTimelineScale.Precision? {
    isBlocked = isBlocked || blocked
    guard !isBlocked, !isLocked, delta.isFinite else { return nil }
    cumulative = min(1, max(-1, cumulative + delta))
    guard abs(cumulative) >= Self.threshold else { return nil }
    isLocked = true
    let target: CalendarTimelineScale.Precision = cumulative > 0 ? .fine : .overview
    return target == current ? nil : target
  }

  func stretch(reduceMotion: Bool) -> CGFloat {
    guard !reduceMotion, !isBlocked, !isLocked else { return 1 }
    return 1 + Self.maximumStretch * tanh(cumulative / Self.threshold)
  }
}
