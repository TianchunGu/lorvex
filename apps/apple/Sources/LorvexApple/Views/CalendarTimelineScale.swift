import LorvexCore
import SwiftUI

/// Display density and selection precision; neither changes stored times.
struct CalendarTimelineScale: Equatable {
  static let defaultHeight = LorvexDesign.CalendarMetrics.hourHeight
  static let maximumHeight: CGFloat = 240
  static let fineHeight: CGFloat = 144
  let hourHeight: CGFloat

  init(hourHeight: CGFloat = defaultHeight) {
    self.hourHeight = hourHeight.isFinite
      ? min(Self.maximumHeight, max(Self.defaultHeight, hourHeight)) : Self.defaultHeight
  }

  static var initial: Self {
    #if DEBUG
    let arguments = ProcessInfo.processInfo.arguments
    if arguments.contains("--ui-preview"),
      let index = arguments.firstIndex(of: "-uiPreviewTimelineHourHeight"),
      arguments.indices.contains(index + 1), let height = Double(arguments[index + 1]) {
      return Self(hourHeight: height)
    }
    #endif
    return Self()
  }

  var snapMinutes: Int { hourHeight >= Self.fineHeight ? 5 : 15 }
  var canZoomIn: Bool { hourHeight < Self.maximumHeight }
  var canZoomOut: Bool { hourHeight > Self.defaultHeight }

  func magnified(by delta: CGFloat) -> Self {
    guard delta.isFinite else { return self }
    return Self(hourHeight: hourHeight * max(0, 1 + delta))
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
