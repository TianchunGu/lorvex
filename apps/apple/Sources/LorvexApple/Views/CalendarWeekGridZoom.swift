import AppKit
import LorvexCore
import SwiftUI

extension CalendarWeekGridView {
  var timelineZoomMenu: some View {
    HStack {
      Spacer()
      Picker(selection: Binding(get: { timelineScale.precision }, set: { precision in
        setTimelineScale(CalendarTimelineScale(precision: precision))
      })) {
        Text(LorvexDurationFormat.minutes(15, style: .spoken))
          .tag(CalendarTimelineScale.Precision.overview)
        Text(LorvexDurationFormat.minutes(5, style: .spoken))
          .tag(CalendarTimelineScale.Precision.fine)
      } label: {
        Text(String(localized: "calendar.zoom.title", defaultValue: "Timeline Scale",
          table: "Localizable", bundle: LorvexL10n.bundle))
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .fixedSize()
      .controlSize(.small)
      .background {
        HStack {
          precisionShortcut(.overview, shortcut: "-")
          precisionShortcut(.fine, shortcut: "=")
          precisionShortcut(.overview, shortcut: "0")
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
      }
      .accessibilityLabel(String(localized: "calendar.zoom.title", defaultValue: "Timeline Scale",
        table: "Localizable", bundle: LorvexL10n.bundle))
      .accessibilityValue(LorvexDurationFormat.minutes(snapMinutes, style: .spoken))
      .accessibilityIdentifier("calendar.timeline.zoom")
      .disabled(hasActiveDrag || magnificationAnchor != nil)
    }
    .padding(.horizontal, LorvexDesign.Spacing.s)
    .padding(.vertical, LorvexDesign.Spacing.xs)
  }

  private func precisionShortcut(_ precision: CalendarTimelineScale.Precision,
    shortcut: KeyEquivalent
  ) -> some View {
    Button(LorvexDurationFormat.minutes(precision.minutes, style: .spoken)) {
      setTimelineScale(CalendarTimelineScale(precision: precision))
    }
    .keyboardShortcut(shortcut, modifiers: [.command, .option])
  }

  func magnifyTimeline(delta: CGFloat, phase: NSEvent.Phase, pointerY: CGFloat, viewportHeight: CGFloat) {
    if magnificationAnchor == nil || phase.contains(.began) {
      magnificationAnchor = timelineScroll.anchor(pointerY: pointerY)
      timelineScroll.isMagnifying = true
      timelineGesture.pinch = CalendarTimelinePinch()
      elasticFeedback.anchorY = viewportHeight > 0 ? min(1, max(0, pointerY / viewportHeight)) : 0.5
    }
    let finished = phase.isEmpty || phase.contains(.ended) || phase.contains(.cancelled)
    defer { if finished { endTimelineMagnification() } }
    guard !phase.contains(.cancelled) else { return }
    if let precision = timelineGesture.pinch.update(delta: delta, current: timelineScale.precision,
      blocked: hasActiveDrag || NSEvent.pressedMouseButtons != 0), let anchor = magnificationAnchor {
      applyTimelineScale(CalendarTimelineScale(precision: precision), anchor: anchor)
      settings.timelinePrecision = precision
    }
    let stretch = timelineGesture.pinch.stretch(reduceMotion: reduceMotion || lorvexReduceMotionEnabled)
    if timelineGesture.pinch.isLocked || timelineGesture.pinch.isBlocked { resetElasticFeedback() }
    else { elasticFeedback.scale = stretch }
  }

  func resetElasticFeedback() {
    lorvexAnimated(LorvexDesign.Motion.settle) { elasticFeedback.scale = 1 }
  }

  func endTimelineMagnification() {
    magnificationAnchor = nil
    timelineScroll.isMagnifying = false
    timelineGesture.pinch = CalendarTimelinePinch()
    resetElasticFeedback()
    syncTimelinePrecision()
  }

  func syncTimelinePrecision() {
    guard !hasActiveDrag, magnificationAnchor == nil else { return }
    applyTimelineScale(desiredTimelineScale, anchor: timelineScroll.anchor())
  }

  func setTimelineScale(_ scale: CalendarTimelineScale) {
    guard !hasActiveDrag, magnificationAnchor == nil else { return }
    applyTimelineScale(scale, anchor: timelineScroll.anchor())
    settings.timelinePrecision = scale.precision
  }

  private func applyTimelineScale(_ scale: CalendarTimelineScale, anchor: CalendarTimelineZoomAnchor?) {
    guard scale != timelineScale else { return }
    timelineScroll.pendingAnchor = anchor
    appliedTimelineScale = scale
  }
}
