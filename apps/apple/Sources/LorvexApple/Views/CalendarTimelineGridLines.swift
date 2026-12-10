import LorvexCore
import SwiftUI

/// A single drawing surface for all day columns. Grid lines have no layout or
/// hit-test identity; event blocks and time labels keep their native views.
struct CalendarTimelineGridLines: View {
  let scale: CalendarTimelineScale
  let gutterWidth: CGFloat
  let dayCount: Int
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    Canvas { context, size in
      let pixel = 1 / max(1, displayScale)
      for minute in stride(from: 0, through: 1440, by: scale.snapMinutes) {
        let y = (CGFloat(minute) / 60 * scale.hourHeight * displayScale).rounded() / displayScale
        let opacity = Self.opacity(at: minute)
        context.fill(Path(CGRect(x: gutterWidth, y: y, width: max(0, size.width - gutterWidth), height: pixel)),
          with: .color(Color(nsColor: .separatorColor).opacity(opacity)))
      }
      if dayCount > 0 {
        let width = max(0, size.width - gutterWidth) / CGFloat(dayCount)
        for day in 1...dayCount {
          let x = gutterWidth + CGFloat(day) * width - pixel
          context.fill(Path(CGRect(x: x, y: 0, width: pixel, height: size.height)),
            with: .color(Color(nsColor: .separatorColor)))
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  nonisolated static func opacity(at minute: Int) -> CGFloat {
    if minute.isMultiple(of: 60) { return CalendarWeekGridMetrics.hourLineOpacity }
    if minute.isMultiple(of: 30) { return CalendarWeekGridMetrics.halfHourLineOpacity }
    return CalendarWeekGridMetrics.halfHourLineOpacity * 0.6
  }
}
