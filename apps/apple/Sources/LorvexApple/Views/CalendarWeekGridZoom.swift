import AppKit
import LorvexCore
import SwiftUI

extension CalendarWeekGridView {
  var timelineZoomMenu: some View {
    HStack {
      Spacer()
      Menu {
        Button {
          setTimelineScale(CalendarTimelineScale(hourHeight: hourHeight + CalendarTimelineScale.defaultHeight))
        } label: {
          Label(String(localized: "calendar.zoom.in", defaultValue: "Zoom In",
            table: "Localizable", bundle: LorvexL10n.bundle), systemImage: "plus.magnifyingglass")
        }
        .keyboardShortcut("=", modifiers: [.command, .option])
        .disabled(!timelineScale.canZoomIn)
        Button {
          setTimelineScale(CalendarTimelineScale(hourHeight: hourHeight - CalendarTimelineScale.defaultHeight))
        } label: {
          Label(String(localized: "calendar.zoom.out", defaultValue: "Zoom Out",
            table: "Localizable", bundle: LorvexL10n.bundle), systemImage: "minus.magnifyingglass")
        }
        .keyboardShortcut("-", modifiers: [.command, .option])
        .disabled(!timelineScale.canZoomOut)
        Divider()
        Button(String(localized: "calendar.zoom.reset", defaultValue: "Reset Timeline Scale",
            table: "Localizable", bundle: LorvexL10n.bundle)) {
          setTimelineScale(CalendarTimelineScale())
        }
        .keyboardShortcut("0", modifiers: [.command, .option])
        .disabled(!timelineScale.canZoomOut)
      } label: {
        HStack(spacing: LorvexDesign.Spacing.xs) {
          Image(systemName: "plus.magnifyingglass")
          Text(verbatim: "\(Int(hourHeight / CalendarTimelineScale.defaultHeight * 100))% · \(LorvexDurationFormat.minutes(snapMinutes))")
            .monospacedDigit()
        }
      }
      .menuStyle(.borderlessButton)
      .fixedSize()
      .font(LorvexDesign.Typography.tertiaryText)
      .accessibilityLabel(String(localized: "calendar.zoom.title", defaultValue: "Timeline Scale",
            table: "Localizable", bundle: LorvexL10n.bundle))
      .accessibilityValue(Text(verbatim: "\(Int(hourHeight / CalendarTimelineScale.defaultHeight * 100))% · \(LorvexDurationFormat.minutes(snapMinutes, style: .spoken))"))
      .accessibilityIdentifier("calendar.timeline.zoom")
      .disabled(hasActiveDrag || magnificationAnchor != nil)
    }
    .padding(.horizontal, LorvexDesign.Spacing.s)
    .padding(.vertical, LorvexDesign.Spacing.xs)
  }

  func magnifyTimeline(delta: CGFloat, phase: NSEvent.Phase, pointerY: CGFloat, viewportHeight: CGFloat) {
    defer {
      if phase.isEmpty || phase.contains(.ended) || phase.contains(.cancelled) { magnificationAnchor = nil }
    }
    guard !hasActiveDrag, NSEvent.pressedMouseButtons == 0 else { return }
    if magnificationAnchor == nil || phase.contains(.began) {
      magnificationAnchor = CalendarTimelineZoomAnchor(offset: timeAxis.geometry.offset,
        pointerY: pointerY, viewportHeight: viewportHeight, hourHeight: hourHeight)
    }
    if let anchor = magnificationAnchor {
      applyTimelineScale(timelineScale.magnified(by: delta), anchor: anchor)
    }
  }

  func setTimelineScale(_ scale: CalendarTimelineScale) {
    guard !hasActiveDrag, magnificationAnchor == nil else { return }
    let height = timeAxis.geometry.viewportHeight
    let anchor = CalendarTimelineZoomAnchor(offset: timeAxis.geometry.offset,
      pointerY: height / 2, viewportHeight: height, hourHeight: hourHeight)
    applyTimelineScale(scale, anchor: anchor)
  }

  private func applyTimelineScale(_ scale: CalendarTimelineScale, anchor: CalendarTimelineZoomAnchor) {
    guard scale != timelineScale else { return }
    timeAxis.zoomed(to: scale, anchor: anchor)
    timelineScale = scale
  }
}
