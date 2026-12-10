import SwiftUI

/// Gesture samples update only the rendering modifier, never the hosted grid.
@MainActor @Observable
final class CalendarTimelineElasticFeedback {
  var scale: CGFloat = 1
  var anchorY: CGFloat = 0.5
}

@MainActor
final class CalendarTimelineGesture {
  var pinch = CalendarTimelinePinch()
}

struct CalendarTimelineElasticModifier: ViewModifier {
  let feedback: CalendarTimelineElasticFeedback
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .scaleEffect(x: 1, y: reduceMotion ? 1 : feedback.scale,
        anchor: UnitPoint(x: 0.5, y: feedback.anchorY))
      .clipped()
  }
}
