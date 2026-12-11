import AppKit
import SwiftUI

/// Place the control inside its native item using real layout insets, so
/// clicks, keyboard focus, accessibility and popover anchors share its position.
struct WorkspaceCenteredToolbarContent<Content: View>: View {
  let layout: WorkspaceToolbarLayout?
  @Environment(\.layoutDirection) private var layoutDirection
  @ViewBuilder var content: Content

  var body: some View {
    let correction = (layout?.centerOffset ?? 0) * (layoutDirection == .rightToLeft ? -1 : 1)
    content
      .fixedSize()
      .background(WorkspaceToolbarControlMarker(layout: layout))
      .padding(.leading, max(0, (layout?.interactionPadding ?? 0) + correction))
      .padding(.trailing, max(0, (layout?.interactionPadding ?? 0) - correction))
  }
}

/// A geometry witness inside the visual control, used by real-window tests.
struct WorkspaceToolbarControlMarker: NSViewRepresentable {
  let layout: WorkspaceToolbarLayout?

  func makeNSView(context: Context) -> MarkerView {
    let view = MarkerView()
    view.layoutState = layout
    return view
  }

  func updateNSView(_ view: MarkerView, context: Context) {
    view.layoutState = layout
    layout?.contentDidLayout?()
  }

  final class MarkerView: NSView {
    weak var layoutState: WorkspaceToolbarLayout?

    override func layout() {
      super.layout()
      layoutState?.contentDidLayout?()
    }
  }
}

/// Preserve the full period name when it fits; the compact jump keeps the
/// same help, accessibility name, action, and keyboard command.
struct WorkspaceToolbarCurrentJumpLabel: View {
  let title: String

  var body: some View {
    ViewThatFits(in: .horizontal) {
      Text(title).fixedSize()
      Image(systemName: "arrow.uturn.backward")
    }
  }
}

/// Registers the content owner separately from the toolbar host, which AppKit
/// can keep alive while animating a workspace's outgoing toolbar items.
struct WorkspaceToolbarOwner: NSViewRepresentable {
  @Environment(WorkspaceToolbarContext.self) private var context: WorkspaceToolbarContext?
  let layout: WorkspaceToolbarLayout
  var isPresented = true

  func makeNSView(context: Context) -> OwnerView {
    let view = OwnerView()
    view.layoutState = layout
    view.isPresented = isPresented
    view.context = self.context
    return view
  }
  func updateNSView(_ view: OwnerView, context: Context) {
    if view.layoutState !== layout { view.layoutState?.ownerWindow = nil }
    view.layoutState = layout
    view.isPresented = isPresented
    view.context = self.context
    view.publishOwner()
  }

  final class OwnerView: NSView {
    weak var layoutState: WorkspaceToolbarLayout?
    var isPresented = true
    weak var context: WorkspaceToolbarContext?

    func publishOwner() {
      layoutState?.ownerWindow = isPresented && layoutState?.isRetired == false ? window : nil
      let model = layoutState
      let registry = context
      DispatchQueue.main.async { [weak self, weak model, weak registry] in
        guard let model, let registry else { return }
        if let self, self.layoutState === model, model.ownerWindow != nil, !model.isRetired {
          if registry.activeLayout !== model { registry.activeLayout = model }
        } else if registry.activeLayout === model { registry.activeLayout = nil }
      }
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      publishOwner()
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}
