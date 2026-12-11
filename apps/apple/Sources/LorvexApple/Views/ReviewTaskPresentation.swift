import AppKit
import LorvexCore
import SwiftUI

/// A single Review window owns its editor and any navigation waiting for its draft.
@MainActor @Observable
final class ReviewTaskPresentation {
  private(set) var selection: ReviewTaskSheet.Selection?
  private(set) var closing = false
  @ObservationIgnored weak var window: NSWindow?
  private var refresh: (() async -> Void)?
  private var afterClose: (() -> Void)?

  func open(_ id: LorvexTask.ID, from parent: AppStore, undoManager: UndoManager?,
    refresh: @escaping () async -> Void
  ) {
    guard selection == nil else { return }
    selection = .init(id: id, from: parent, undoManager: undoManager)
    self.refresh = refresh
  }

  var hasNestedPresentation: Bool {
    guard let editor = selection?.store else { return false }
    return window?.attachedSheet != nil
      || window?.childWindows?.contains(where: {
        $0.isVisible && !$0.ignoresMouseEvents && $0.canBecomeKey
      }) == true
      || editor.errorMessage != nil
      || editor.pendingPermanentDeleteTask != nil || editor.pendingRecurringCancelTaskID != nil
      || editor.pendingRecurringBatchCancel != nil
  }

  /// Run immediately without a card. Otherwise wait for its draft and refresh.
  /// A second navigation while saving replaces the pending destination.
  @discardableResult
  func close(then action: (() -> Void)? = nil) -> Task<Void, Never>? {
    guard let editor = selection?.store else { action?(); return nil }
    guard !hasNestedPresentation else { return nil }
    if let action { afterClose = action }
    guard !closing else { return nil }
    closing = true
    return Task {
      defer {
        if selection?.store === editor {
          closing = false
          afterClose = nil
        }
      }
      if editor.taskDetailDraftTaskID != nil, !editor.taskDetailTitleIsValid {
        editor.errorMessage = UserFacingError.Reason.titleRequired.localizedMessage
        return
      }
      // Keep the editor bound until both existing rows and a newly typed row
      // have been written. A failed write leaves every field available to retry.
      await editor.addChecklistItemToSelectedTask()
      guard editor.errorMessage == nil else { return }
      if let id = editor.selectedTaskID, let draft = editor.taskDraftLeftBehind(for: id) {
        guard await editor.writeTaskDraftLeftBehind(draft, taskID: id) else { return }
        editor.taskDetailDraftTaskID = nil
      }
      editor.selectedTaskID = nil
      await editor.waitForLeftBehindDraftWrites()
      guard editor.errorMessage == nil else { return }
      guard selection?.store === editor else { return }
      await refresh?()
      guard selection?.store === editor else { return }
      let destination = afterClose
      end()
      destination?()
    }
  }

  func end() {
    guard let editor = selection?.store else { return }
    editor.reviewUndoDestination?.history.finish()
    editor.stopDetachedWindowObservers()
    editor.selectedTaskID = nil
    Task { await editor.waitForLeftBehindDraftWrites() }
    selection = nil
    closing = false
    window = nil
    refresh = nil
    afterClose = nil
  }
}

/// Intercept the window's Close shortcut before AppKit dispatches its menu
/// equivalent. Native sheets, popovers and IME composition keep their keys.
struct ReviewTaskWindowKeys: NSViewRepresentable {
  let presentation: ReviewTaskPresentation

  func makeNSView(context: Context) -> KeyView {
    let view = KeyView()
    view.presentation = presentation
    return view
  }

  func updateNSView(_ view: KeyView, context: Context) {
    view.bind(to: presentation)
  }
  static func dismantleNSView(_ view: KeyView, coordinator: ()) { view.stop() }

  final class KeyView: NSView {
    weak var presentation: ReviewTaskPresentation?
    private var monitor: Any?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func bind(to presentation: ReviewTaskPresentation) {
      self.presentation = presentation
      if let window { presentation.window = window }
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      stop()
      guard let window else { return }
      presentation?.window = window
      monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        let handled = MainActor.assumeIsolated { self?.handle(event) == true }
        return handled ? nil : event
      }
    }

    func handle(_ event: NSEvent) -> Bool {
      guard let window, event.window === window, let presentation,
        presentation.selection != nil, !presentation.hasNestedPresentation else { return false }
      let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
      let escape = event.keyCode == 53 && modifiers.isEmpty
      let close = modifiers == .command && event.charactersIgnoringModifiers == "w"
      guard close || (escape && (window.firstResponder as? NSTextView)?.hasMarkedText() != true)
      else { return false }
      presentation.close()
      return true
    }

    func stop() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }
  }
}

/// Native search reads typed text synchronously while navigation waits for a save.
@MainActor @Observable
final class ReviewSearchDraft {
  private var pendingText: String?

  func binding(to query: Binding<String>, presentation: ReviewTaskPresentation) -> Binding<String> {
    Binding(get: { self.pendingText ?? query.wrappedValue }, set: { value in
      self.pendingText = value
      presentation.close { self.commit(to: query) }
    })
  }

  func clear() { pendingText = nil }

  func commit(to query: Binding<String>) {
    guard let pendingText else { return }
    query.wrappedValue = pendingText
    self.pendingText = nil
  }
}

/// Focus may return to a page without changing its controls' focus effects.
struct ReviewFocusAnchor: ViewModifier {
  var focused: FocusState<Bool>.Binding

  func body(content: Content) -> some View {
    content
      .environment(\.isFocusEffectEnabled, true)
      .focusable()
      .focusEffectDisabled()
      .focused(focused)
  }
}
