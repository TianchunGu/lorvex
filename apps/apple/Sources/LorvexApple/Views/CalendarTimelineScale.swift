import LorvexCore
import SwiftUI

/// Display density and selection precision; neither changes stored times.
struct CalendarTimelineScale: Equatable {
  static let defaultHeight = LorvexDesign.CalendarMetrics.hourHeight
  static let fineHeight: CGFloat = 144
  enum Precision: String, CaseIterable {
    case overview, fine
    var minutes: Int { self == .fine ? 5 : 15 }
  }
  let precision: Precision
  var hourHeight: CGFloat { precision == .fine ? Self.fineHeight : Self.defaultHeight }
  var snapMinutes: Int { precision.minutes }

  init(precision: Precision = .overview) { self.precision = precision }

  init(hourHeight: CGFloat) {
    precision = hourHeight.isFinite && hourHeight >= Self.fineHeight ? .fine : .overview
  }

  static func resolved(precision: Precision, arguments: [String] = ProcessInfo.processInfo.arguments) -> Self {
    #if DEBUG
    if arguments.contains("--ui-preview"),
      let index = arguments.firstIndex(of: "-uiPreviewTimelineHourHeight"),
      arguments.indices.contains(index + 1), let height = Double(arguments[index + 1]) {
      return Self(hourHeight: height)
    }
    #endif
    return Self(precision: precision)
  }

  /// Both preview and commit use this range, including the midnight clamp.
  func creation(from startY: CGFloat, to endY: CGFloat) -> Range<Int> {
    let top = min(startY, endY)
    let bottom = max(startY, endY)
    if bottom - top < hourHeight * CGFloat(snapMinutes) / 60 {
      let start = CalendarGridMove.dropStart(atY: top, hourHeight: hourHeight,
        duration: 60, snap: snapMinutes)
      return start..<start + 60
    }
    let start = CalendarGridMove.dropStart(atY: top, hourHeight: hourHeight, duration: 0,
      snap: snapMinutes)
    let rawEnd = min(1440, max(0, bottom / hourHeight * 60))
    let end = Int(ceil(rawEnd / CGFloat(snapMinutes))) * snapMinutes
    let length = min(1440, max(CalendarGridMove.snapMinutes, end - start))
    let clampedStart = min(start, 1440 - length)
    return clampedStart..<clampedStart + length
  }
}

struct CalendarTimelineZoomAnchor {
  let minute: CGFloat
  let viewportY: CGFloat
  let viewportHeight: CGFloat

  init(offset: CGFloat, pointerY: CGFloat, viewportHeight: CGFloat, hourHeight: CGFloat) {
    self.viewportHeight = max(0, viewportHeight)
    viewportY = min(max(0, pointerY), max(0, viewportHeight))
    minute = min(1440, max(0, (offset + viewportY) / hourHeight * 60))
  }

  func offset(at scale: CalendarTimelineScale) -> CGFloat {
    min(max(0, scale.hourHeight * 24 - viewportHeight),
      max(0, minute / 60 * scale.hourHeight - viewportY))
  }
}
