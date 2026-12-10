import AppKit
import SwiftUI

/// Holds the live viewport, without publishing scroll frames into SwiftUI state.
@MainActor
final class CalendarTimelineScrollController {
  weak var viewport: CalendarTimelineNativeScrollView?
  var pendingAnchor: CalendarTimelineZoomAnchor?
  var isMagnifying = false {
    didSet { viewport?.isMagnifying = isMagnifying }
  }

  func anchor(pointerY: CGFloat? = nil) -> CalendarTimelineZoomAnchor? {
    viewport?.anchor(pointerY: pointerY)
  }
}

/// AppKit owns the document's explicit size and clip origin. A precision change
/// lays out the new SwiftUI content and scrolls it before returning to the run loop.
struct CalendarTimelineScrollView<Content: View>: NSViewRepresentable {
  let controller: CalendarTimelineScrollController
  let tracker: CalendarTimeAxisTracker
  let scale: CalendarTimelineScale
  let anchorHour: Int
  let signature: String
  @ViewBuilder let content: () -> Content

  func makeNSView(context: Context) -> CalendarTimelineNativeScrollView {
    let view = CalendarTimelineNativeScrollView()
    view.tracker = tracker
    controller.viewport = view
    return view
  }

  func updateNSView(_ view: CalendarTimelineNativeScrollView, context: Context) {
    // Beginning/ending a pinch changes the controls' enabled state. Keep that
    // SwiftUI update out of the document unless the precision actually changes.
    guard !controller.isMagnifying || view.scale != scale else { return }
    view.update(content: AnyView(content().environment(\.self, context.environment)),
      scale: scale, anchorHour: anchorHour, signature: signature, anchor: controller.pendingAnchor)
    controller.pendingAnchor = nil
  }

  static func dismantleNSView(_ view: CalendarTimelineNativeScrollView, coordinator: ()) {
    view.documentView = nil
  }
}

final class CalendarTimelineNativeScrollView: NSScrollView {
  private let host = NSHostingView(rootView: AnyView(EmptyView()))
  var tracker = CalendarTimeAxisTracker()
  var isMagnifying = false
  fileprivate(set) var scale: CalendarTimelineScale?
  private var anchorHour = 0
  private var signature: String?
  private var updating = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    drawsBackground = false
    hasVerticalScroller = false
    hasHorizontalScroller = false
    verticalScrollElasticity = .none
    horizontalScrollElasticity = .none
    let clip = CalendarTimelineClipView()
    clip.drawsBackground = false
    clip.originChanged = { [weak self] in
      guard let self, !self.updating else { return }
      self.tracker.personScrolled()
      self.reportGeometry()
    }
    contentView = clip
    host.sizingOptions = []
    documentView = host
  }

  required init?(coder: NSCoder) { nil }

  func anchor(pointerY: CGFloat? = nil) -> CalendarTimelineZoomAnchor? {
    guard let scale else { return nil }
    let clip = contentView.bounds
    return CalendarTimelineZoomAnchor(offset: clip.minY, pointerY: pointerY ?? clip.height / 2,
      viewportHeight: clip.height, hourHeight: scale.hourHeight)
  }

  func update(content: AnyView, scale: CalendarTimelineScale, anchorHour: Int,
    signature: String, anchor: CalendarTimelineZoomAnchor?
  ) {
    let changedScale = self.scale != nil && self.scale != scale
    let zoomAnchor = changedScale ? (anchor ?? self.anchor()) : nil
    let changedRange = self.signature != nil && self.signature != signature
    let changedHour = self.anchorHour != anchorHour
    self.scale = scale
    self.anchorHour = anchorHour
    self.signature = signature
    updating = true
    // Disable implicit AppKit and SwiftUI layout animation: only the separate
    // resistance effect animates. Height and clip origin must land together.
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0
      context.allowsImplicitAnimation = false
      host.rootView = AnyView(content.transaction { transaction in
        if changedScale {
          transaction.animation = nil
          transaction.disablesAnimations = true
        }
      })
      sizeDocument()
      host.layoutSubtreeIfNeeded()
      if let zoomAnchor {
        tracker.precisionChanged()
        scroll(to: zoomAnchor.offset(at: scale))
      } else if changedRange {
        place(tracker.rangeChanged(anchorHour: anchorHour, hourHeight: scale.hourHeight))
      } else if changedHour {
        place(tracker.anchorMoved(toHour: anchorHour, hourHeight: scale.hourHeight))
      }
      reportGeometry()
    }
    updating = false
  }

  override func layout() {
    super.layout()
    guard !updating, scale != nil else { return }
    updating = true
    sizeDocument()
    reportGeometry()
    updating = false
  }

  override func scrollWheel(with event: NSEvent) {
    guard !isMagnifying else { return }
    tracker.personScrolled()
    super.scrollWheel(with: event)
    reportGeometry()
  }

  private func sizeDocument() {
    guard let scale else { return }
    let size = NSSize(width: contentSize.width, height: scale.hourHeight * 24)
    if host.frame.size != size { host.setFrameSize(size) }
  }

  private func reportGeometry() {
    guard let scale else { return }
    let geometry = CalendarTimeAxisGeometry(
      scrollableHeight: contentView.bounds.height > 0
        ? max(0, host.frame.height - contentView.bounds.height) : 0,
      offset: contentView.bounds.minY)
    place(tracker.geometryChanged(to: geometry, anchorHour: anchorHour, hourHeight: scale.hourHeight))
  }

  private func place(_ request: CalendarTimeAxisTracker.Request?) {
    if let request { scroll(to: request.offset) }
  }

  private func scroll(to offset: CGFloat) {
    contentView.scroll(to: NSPoint(x: 0, y: offset))
    reflectScrolledClipView(contentView)
  }
}

private final class CalendarTimelineClipView: NSClipView {
  var originChanged: (() -> Void)?
  override func setBoundsOrigin(_ newOrigin: NSPoint) {
    let previous = bounds.origin
    super.setBoundsOrigin(newOrigin)
    if bounds.origin != previous { originChanged?() }
  }
}
