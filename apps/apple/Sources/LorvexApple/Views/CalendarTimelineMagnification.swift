import AppKit
import SwiftUI

/// Observes only magnify events inside this scroll viewport, including events
/// above blocks. A transparent NSView never competes with the grid's hit tests.
struct CalendarTimelineMagnification: NSViewRepresentable {
  let magnify: (CGFloat, NSEvent.Phase, CGFloat, CGFloat) -> Void

  func makeNSView(context: Context) -> Viewport {
    let view = Viewport()
    view.magnify = magnify
    return view
  }

  func updateNSView(_ view: Viewport, context: Context) { view.magnify = magnify }

  static func dismantleNSView(_ view: Viewport, coordinator: ()) { view.stopMonitoring() }

  final class Viewport: NSView {
    var magnify: ((CGFloat, NSEvent.Phase, CGFloat, CGFloat) -> Void)?
    private var monitor: Any?
    private var isMagnifying = false
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      stopMonitoring()
      guard window != nil else { return }
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.magnify, .scrollWheel]) { [weak self] event in
        let consumed = MainActor.assumeIsolated {
          guard let self, event.window === self.window else { return false }
          if event.type == .scrollWheel { return self.isMagnifying }
          let point = self.convert(event.locationInWindow, from: nil)
          return self.receive(delta: event.magnification, phase: event.phase, at: point)
        }
        return consumed ? nil : event
      }
    }

    func receive(delta: CGFloat, phase: NSEvent.Phase, at point: CGPoint) -> Bool {
      guard isMagnifying || bounds.contains(point) else { return false }
      isMagnifying = !phase.isEmpty && !phase.contains(.ended) && !phase.contains(.cancelled)
      magnify?(delta, phase, point.y, bounds.height)
      return true
    }

    func stopMonitoring() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
      isMagnifying = false
    }
  }
}
