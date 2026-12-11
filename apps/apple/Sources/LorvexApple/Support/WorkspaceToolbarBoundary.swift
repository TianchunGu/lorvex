import AppKit
import LorvexCore
import SwiftUI

/// SwiftUI installs the sidebar separator, but omits the inspector separator
/// when that inspector has no toolbar of its own. Keep the native separator
/// after *all* workspace items, including the window-owned search item.
/// AppKit owns tracking and search-field compression. Its centered group has
/// asymmetric native insets, so the hosted mode control uses bounded layout
/// insets within its native item, measured after toolbar reconciliation.
struct WorkspaceToolbarBoundary: NSViewRepresentable {
  let layout: MainWindowLayout
  let selection: SidebarSelection

  func makeNSView(context: Context) -> BoundaryView {
    let view = BoundaryView()
    view.layoutState = layout
    view.selection = selection
    return view
  }
  func updateNSView(_ view: BoundaryView, context: Context) {
    view.selection = selection
    view.scheduleUpdate()
  }

  final class BoundaryView: NSView {
    weak var layoutState: MainWindowLayout?
    private var observers: [Task<Void, Never>] = []
    var selection: SidebarSelection = .today
    private var updateScheduled = false
    private var toolbarViewIDs: Set<ObjectIdentifier> = []
    private weak var searchItem: NSSearchToolbarItem?
    private var searchWidthLimit: NSLayoutConstraint?
    private var searchEditingWidth: NSLayoutConstraint?
    private var preferredSearchWidth: CGFloat = 0
    private var searchIsEditing = false

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      observers.forEach { $0.cancel() }
      observers = []
      guard let window else { return }
      for name in [NSToolbar.willAddItemNotification, NSToolbar.didRemoveItemNotification] {
        observers.append(Task { @MainActor [weak self, weak window] in
          for await notification in NotificationCenter.default.notifications(named: name) {
            guard let self, let toolbar = notification.object as? NSToolbar,
              toolbar === window?.toolbar else { continue }
            self.scheduleUpdate()
          }
        })
      }
      for name in [NSWindow.didResizeNotification, NSSplitView.didResizeSubviewsNotification,
        NSView.frameDidChangeNotification, NSWindow.didUpdateNotification] {
        observers.append(Task { @MainActor [weak self, weak window] in
          for await notification in NotificationCenter.default.notifications(named: name) {
            guard let self else { return }
            let sourceWindow = (notification.object as? NSWindow) ?? (notification.object as? NSView)?.window
            guard sourceWindow === window else { continue }
            // Focus can change without moving a toolbar view. Only an editing
            // transition may schedule work from this otherwise frequent event.
            if name == NSWindow.didUpdateNotification {
              let editing = self.searchItem?.searchField.currentEditor() != nil
              guard editing != self.searchIsEditing else { continue }
              self.searchIsEditing = editing
            }
            if name == NSView.frameDidChangeNotification {
              guard let source = notification.object as? NSView,
                self.toolbarViewIDs.contains(ObjectIdentifier(source)) else { continue }
            }
            self.scheduleUpdate()
          }
        })
      }
      scheduleUpdate()
    }

    override func layout() {
      super.layout()
      scheduleUpdate()
    }

    func scheduleUpdate() {
      guard !updateScheduled else { return }
      updateScheduled = true
      // Leave SwiftUI/AppKit's current item reconciliation before reading or
      // changing the toolbar. Do not force a nested window layout here.
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.updateScheduled = false
        if self.installSeparator() {
          self.scheduleUpdate()
          return
        }
        self.fitSearchBesideModeControl()
        self.centerModeControl()
      }
    }

    private func installSeparator() -> Bool {
      guard let toolbar = window?.toolbar else { return false }
      var changed = false
      let identifier = NSToolbarItem.Identifier.inspectorTrackingSeparator
      if let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == identifier }),
        index != toolbar.items.count - 1 {
        toolbar.removeItem(at: index)
        changed = true
      }
      if !toolbar.items.contains(where: { $0.itemIdentifier == identifier }) {
        toolbar.insertItem(withItemIdentifier: identifier, at: toolbar.items.count)
        changed = true
      }
      // SwiftUI can replace its native inspector split while keeping the
      // toolbar alive. Automatic discovery runs only when the item is made;
      // explicitly rebind to this workspace's current enclosing split.
      guard let separator = toolbar.items.last as? NSTrackingSeparatorToolbarItem else { return changed }
      var ancestor = superview
      while let view = ancestor {
        if let split = view as? NSSplitView, split.isVertical, split.arrangedSubviews.count == 2,
          isDescendant(of: split.arrangedSubviews[0]) {
          if separator.splitView !== split {
            separator.splitView = split
            changed = true
          }
          return changed
        }
        ancestor = view.superview
      }
      return changed
    }

    /// A hidden sidebar gives its content width back, but window controls and
    /// the sidebar toggle still occupy the toolbar's leading region.
    private func toolbarWorkspaceRect(_ toolbar: NSToolbar) -> CGRect {
      var rect = convert(bounds, to: nil)
      if let divider = toolbar.items.firstIndex(where: {
        $0 is NSTrackingSeparatorToolbarItem && $0.itemIdentifier != .inspectorTrackingSeparator
      }) {
        let chromeRight = toolbar.items[..<divider].compactMap { item -> CGFloat? in
          guard let view = item.view, view.window === window else { return nil }
          return view.convert(view.bounds, to: nil).maxX
        }.max() ?? rect.minX
        let left = max(rect.minX, chromeRight + LorvexDesign.Spacing.s)
        rect.size.width = max(0, rect.maxX - left)
        rect.origin.x = left
      }
      return rect
    }

    private func activeMode(in toolbar: NSToolbar) -> (NSView, WorkspaceToolbarLayout)? {
      guard let window,
        let item = toolbar.visibleItems?.first(where: { toolbar.centeredItemIdentifiers.contains($0.itemIdentifier) }),
        let view = item.view, view.window === window else { return nil }
      func marker(in view: NSView) -> WorkspaceToolbarControlMarker.MarkerView? {
        if let marker = view as? WorkspaceToolbarControlMarker.MarkerView { return marker }
        return view.subviews.lazy.compactMap { marker(in: $0) }.first
      }
      guard let model = marker(in: view)?.layoutState, model.workspace == selection, !model.isRetired,
        model.ownerWindow === window else { return nil }
      return (view, model)
    }

    private func centerModeControl() {
      guard let window, let toolbar = window.toolbar, let windowLayout = layoutState,
        let (view, model) = activeMode(in: toolbar) else { return }
      model.contentDidLayout = { [weak self] in self?.scheduleUpdate() }
      // The platter can move several levels above the item viewer without
      // laying out the hosted control. Track the entire toolbar ancestry,
      // stopping before the window frame and its workspace split hierarchy.
      toolbarViewIDs = []
      var tracked: NSView? = view
      while let current = tracked, current !== window.contentView?.superview {
        current.postsFrameChangedNotifications = true
        toolbarViewIDs.insert(ObjectIdentifier(current))
        tracked = current.superview
      }
      let workspace = toolbarWorkspaceRect(toolbar)
      let native = view.convert(view.bounds, to: nil)
      // Reserve the leading chrome's half-width independently of the visual
      // correction. Deriving padding from that correction feeds toolbar
      // compression back into its own item size. Keep the largest chrome
      // reading during a sidebar transition, then reset when it is visible.
      let chromePadding = max(0, workspace.minX - convert(bounds, to: nil).minX) / 2
        + LorvexDesign.Spacing.s
      let interactionPadding = windowLayout.isSidebarVisible
        ? LorvexDesign.Spacing.s : max(model.interactionPadding, chromePadding)
      if model.interactionPadding != interactionPadding {
        model.centerOffset = 0
        model.interactionPadding = interactionPadding
        scheduleUpdate()
        return
      }
      let navigationWidth = max(0, workspace.width / 2 - native.width / 2 - LorvexDesign.Spacing.m)
      if model.navigationWidth != navigationWidth {
        model.navigationWidth = navigationWidth
      }
      guard workspace.width > 0, native.width > 0,
        workspace.minX.isFinite, workspace.maxX.isFinite, native.midX.isFinite else {
        model.centerOffset = 0
        return
      }
      let contentWidth = max(0, native.width - 2 * interactionPadding)
      let trailingIDs: Set<String> = ["calendar.planRail.toggle", "calendar.create"]
      var leading = workspace.minX
      var trailing = workspace.maxX
      for item in toolbar.visibleItems ?? [] {
        guard !toolbar.centeredItemIdentifiers.contains(item.itemIdentifier),
          !(item is NSTrackingSeparatorToolbarItem),
          let other = (item as? NSSearchToolbarItem)?.searchField ?? item.view,
          other.window === window else { continue }
        let rect = other.convert(other.bounds, to: nil)
        guard rect.maxX >= workspace.minX, rect.width > 0 else { continue }
        if item is NSSearchToolbarItem || trailingIDs.contains(item.itemIdentifier.rawValue) {
          trailing = min(trailing, rect.minX - LorvexDesign.Spacing.s)
        } else {
          leading = max(leading, rect.maxX + LorvexDesign.Spacing.s)
        }
      }
      // Keep every layout inset nonnegative. A stale native frame can never
      // throw the control outside its actual item while AppKit is reflowing.
      let lower = max(leading + contentWidth / 2, native.midX - interactionPadding)
      let upper = min(trailing - contentWidth / 2, native.midX + interactionPadding)
      let scale = window.backingScaleFactor
      let target = (workspace.midX * scale).rounded() / scale
      let correction = lower <= upper ? min(upper, max(lower, target)) - native.midX : 0
      if model.centerOffset != correction { model.centerOffset = correction }
    }

    /// Reserve the centered control and the trailing actions before letting
    /// search expand. Native search collapses on its own when this cap is small;
    /// its focused width uses the same budget, so Find cannot displace the mode.
    private func fitSearchBesideModeControl() {
      guard let toolbar = window?.toolbar,
        let search = toolbar.items.compactMap({ $0 as? NSSearchToolbarItem }).first else { return }
      if search !== searchItem {
        searchWidthLimit?.isActive = false
        searchEditingWidth?.isActive = false
        searchItem = search
        preferredSearchWidth = search.preferredWidthForSearchField
        searchWidthLimit = search.searchField.widthAnchor.constraint(lessThanOrEqualToConstant: preferredSearchWidth)
        searchWidthLimit?.isActive = true
        searchEditingWidth = search.searchField.widthAnchor.constraint(equalToConstant: preferredSearchWidth)
      }
      let actionIDs: Set<String> = ["calendar.planRail.toggle", "calendar.create"]
      let actions = toolbar.items.filter { actionIDs.contains($0.itemIdentifier.rawValue) }
      let mode = toolbar.items.first { toolbar.centeredItemIdentifiers.contains($0.itemIdentifier) }
      for item in actions + [mode].compactMap({ $0 }) where item.visibilityPriority != .high {
        item.visibilityPriority = .high
      }
      guard let modeView = mode?.view else {
        searchEditingWidth?.isActive = false
        searchWidthLimit?.constant = preferredSearchWidth
        search.preferredWidthForSearchField = preferredSearchWidth
        return
      }
      let workspace = toolbarWorkspaceRect(toolbar)
      let spacing = LorvexDesign.Spacing.s
      let reserved = actions.reduce(CGFloat.zero) { $0 + ($1.view?.fittingSize.width ?? 0) } + spacing * CGFloat(actions.count + 2)
      let modeWidth = activeMode(in: toolbar)?.0.bounds.width ?? modeView.fittingSize.width
      let available = workspace.width / 2 - modeWidth / 2 - reserved
      let minimum = search.searchField.bounds.height
      let budget = min(preferredSearchWidth, max(minimum, available.rounded(.down)))
      // A collapsed native field centers its icon inside the allocated width.
      // Give that representation only its icon width; editing may use the full
      // available budget without displacing the mode control.
      let editing = search.searchField.currentEditor() != nil
      let collapsed = budget < preferredSearchWidth * 0.75 && !editing
      let width = collapsed ? minimum : budget
      if searchEditingWidth?.constant != width {
        searchEditingWidth?.isActive = false
        searchEditingWidth?.constant = width
      }
      if searchWidthLimit?.constant != width { searchWidthLimit?.constant = width }
      if search.preferredWidthForSearchField != width { search.preferredWidthForSearchField = width }
      // Changing preferredWidth updates the native item's allocation, but an
      // already focused field can retain its old icon-sized bounds inside it.
      if searchEditingWidth?.isActive != editing { searchEditingWidth?.isActive = editing }
    }

    deinit {
      observers.forEach { $0.cancel() }
    }
  }
}
