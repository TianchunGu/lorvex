import AppKit
import SwiftUI
import Testing

@testable import LorvexApple
@testable import LorvexCore

@MainActor
struct ReviewTaskPresentationTests {
  @Test func closingSavesTheDraftThenRefreshesBeforeNavigation() async throws {
    let core = try await makeSeededInMemoryCore()
    let parent = AppStore(core: core)
    await parent.refresh()
    let task = try #require(parent.today.tasks.first)
    let row = try await core.addTaskChecklistItem(taskID: task.id, text: "First")
    let rowID = try #require(row.checklistItems.last?.id)
    let overlay = parent.mainReviewTask
    var events: [String] = []
    overlay.open(task.id, from: parent, undoManager: nil) { events.append("refresh") }
    let editor = try #require(overlay.selection?.store)
    await editor.loadDetachedTaskWindow(taskID: task.id)
    editor.taskDetailTitle = "Updated title"
    editor.taskDetailNotes = "Updated notes"
    editor.taskDetailChecklistDrafts[rowID] = "Edited row"
    editor.taskDetailNewChecklistText = "New row"

    let close = overlay.close()
    overlay.close { events.append("navigate") }
    await close?.value

    let saved = try await core.loadTask(id: task.id)
    #expect(saved.title == "Updated title")
    #expect(saved.notes == "Updated notes")
    #expect(saved.checklistItems.contains { $0.id == rowID && $0.text == "Edited row" })
    #expect(saved.checklistItems.filter { $0.text == "New row" }.count == 1)
    #expect(overlay.selection == nil)
    #expect(events == ["refresh", "navigate"])
  }

  @Test func failedSavesKeepTheDraftAndDiscardPendingNavigation() async throws {
    let parent = AppStore(core: try await makeSeededInMemoryCore())
    await parent.refresh()
    let id = try #require(parent.today.tasks.first?.id)
    let overlay = parent.mainReviewTask
    var refreshes = 0
    var navigated = false
    overlay.open(id, from: parent, undoManager: nil) { refreshes += 1 }
    let editor = try #require(overlay.selection?.store)
    await editor.loadDetachedTaskWindow(taskID: id)
    let invalid = String(repeating: "x", count: 50_001)
    editor.taskDetailNotes = invalid
    for _ in 0..<2 {
      await overlay.close { navigated = true }?.value
      #expect(editor.errorMessage != nil)
      #expect(overlay.selection?.store === editor)
      #expect(editor.selectedTaskID == id)
      #expect(editor.taskDetailNotes == invalid)
      #expect(refreshes == 0)
      editor.errorMessage = nil
    }
    editor.taskDetailNotes = "Corrected"
    await overlay.close()?.value
    #expect(!navigated)
    #expect(refreshes == 1)
    #expect(overlay.selection == nil)
  }

  @Test(arguments: ["reviews.task.backdrop", "task.detail.inspector.close", "escape", "commandW"])
  func windowCloseRoutesPersistTheSameEdit(_ action: String) async throws {
    let core = try await makeSeededInMemoryCore()
    let parent = AppStore(core: core)
    await parent.refresh()
    let id = try #require(parent.today.tasks.first?.id)
    let overlay = parent.mainReviewTask
    let host = NSHostingView(rootView: ReviewsWorkspaceView(store: parent,
      taskPresentation: overlay, mode: .constant(.daily)).environment(\.accessibilityEnabled, true))
    let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 920, height: 720),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    defer { window.contentView = nil }
    host.layoutSubtreeIfNeeded()
    overlay.open(id, from: parent, undoManager: nil) {}
    let editor = try #require(overlay.selection?.store)
    for _ in 0..<100 {
      host.layoutSubtreeIfNeeded()
      if editor.taskDetailDraftTaskID == id, overlay.window === window { break }
      try await Task.sleep(for: .milliseconds(10))
    }
    try #require(editor.taskDetailDraftTaskID == id)
    editor.taskDetailTitle = action
    if action == "escape" || action == "commandW" {
      let escape = action == "escape"
      let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: escape ? [] : .command, timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: escape ? "\u{1b}" : "w", charactersIgnoringModifiers: escape ? "\u{1b}" : "w",
        isARepeat: false, keyCode: escape ? 53 : 13))
      let keys = try #require(keyView(in: host))
      #expect(keys.handle(key))
    } else {
      let app = NSApplication.shared
      let enhanced = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
      let previous = app.accessibilityAttributeValue(enhanced)
      app.accessibilitySetValue(true, forAttribute: enhanced)
      defer { app.accessibilitySetValue(previous, forAttribute: enhanced) }
      host.layoutSubtreeIfNeeded()
      let button = try #require(element(action, in: host))
      try #require(button.accessibilityPerformPress?() == true)
    }
    for _ in 0..<100 where overlay.selection != nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(overlay.selection == nil)
    #expect(try await core.loadTask(id: id).title == action)
  }

  @Test(arguments: [false, true])
  func reopeningDuringFadeLoadsANewEditor(sameTask: Bool) async throws {
    let parent = AppStore(core: try await makeSeededInMemoryCore())
    await parent.refresh()
    let first = try #require(parent.today.tasks.first?.id)
    let second = sameTask ? first : try #require(parent.today.tasks.dropFirst().first?.id)
    let overlay = parent.mainReviewTask
    let host = NSHostingView(rootView: ReviewsWorkspaceView(store: parent,
      taskPresentation: overlay, mode: .constant(.daily)))
    let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 920, height: 720),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    defer { overlay.end(); window.contentView = nil }
    overlay.open(first, from: parent, undoManager: nil) {}
    for _ in 0..<100 where overlay.selection?.store.selectedTask == nil {
      host.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(10))
    }
    let previous = try #require(overlay.selection?.presentationID)
    await overlay.close()?.value
    overlay.open(second, from: parent, undoManager: nil) {}
    #expect(overlay.selection?.presentationID != previous)
    for _ in 0..<100 {
      host.layoutSubtreeIfNeeded()
      if overlay.selection?.store.selectedTask?.id == second, overlay.window === window { break }
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(overlay.selection?.store.selectedTask?.id == second)
    #expect(overlay.window === window)
    let keys = try #require(keyView(in: host))
    overlay.window = nil
    keys.bind(to: overlay)
    #expect(overlay.window === window)
    let child = ReviewInteractiveChildWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    window.addChildWindow(child, ordered: .above)
    child.orderFrontRegardless()
    defer { child.orderOut(nil); window.removeChildWindow(child) }
    #expect(child.canBecomeKey)
    #expect(overlay.hasNestedPresentation)
    #expect(overlay.close() == nil)
    for (characters, keyCode, modifiers) in [("\u{1b}", UInt16(53), NSEvent.ModifierFlags()),
      ("w", UInt16(13), NSEvent.ModifierFlags.command)] {
      let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: characters, charactersIgnoringModifiers: characters,
        isARepeat: false, keyCode: keyCode))
      #expect(!keys.handle(event))
    }
  }

  @Test(arguments: ["nonKey", "ignoresMouse", "hidden"])
  func auxiliaryChildrenAllowClosing(_ kind: String) async throws {
    let parent = AppStore(core: try await makeSeededInMemoryCore())
    await parent.refresh()
    let id = try #require(parent.today.tasks.first?.id)
    let overlay = parent.mainReviewTask
    overlay.open(id, from: parent, undoManager: nil) {}
    let editor = try #require(overlay.selection?.store)
    await editor.loadDetachedTaskWindow(taskID: id)
    let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    let child: NSWindow = kind == "nonKey"
      ? NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
      : ReviewInteractiveChildWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    overlay.window = window
    window.addChildWindow(child, ordered: .above)
    child.ignoresMouseEvents = kind == "ignoresMouse"
    child.orderFrontRegardless()
    if kind == "hidden" { child.orderOut(nil) }
    defer { child.orderOut(nil); window.removeChildWindow(child) }
    #expect(child.isVisible == (kind != "hidden"))
    #expect(child.canBecomeKey == (kind != "nonKey"))
    #expect(!overlay.hasNestedPresentation)
    await overlay.close()?.value
    #expect(overlay.selection == nil)
  }

  @Test(arguments: [false, true])
  func mainMenuWaitsForNewChecklistAndBlocksInvalidDraft(invalid: Bool) async throws {
    let core = try await makeSeededInMemoryCore()
    let parent = AppStore(core: core)
    await parent.refresh()
    parent.navigateToWorkspace(.reviews)
    let id = try #require(parent.today.tasks.first?.id)
    let overlay = parent.mainReviewTask
    overlay.open(id, from: parent, undoManager: nil) {}
    let editor = try #require(overlay.selection?.store)
    await editor.loadDetachedTaskWindow(taskID: id)
    editor.taskDetailNewChecklistText = "Saved through menu"
    if invalid { editor.taskDetailTitle = "" }
    var opened = false
    let navigation = parent.openMainWorkspace(.today) { opened = true }
    #expect(parent.selection == .reviews)
    await navigation?.value
    #expect(opened == !invalid)
    #expect(parent.selection == (invalid ? .reviews : .today))
    if invalid {
      #expect(editor.errorMessage != nil)
      #expect(editor.taskDetailNewChecklistText == "Saved through menu")
    } else {
      #expect(try await core.loadTask(id: id).checklistItems.contains { $0.text == "Saved through menu" })
    }
  }

  @Test func searchRetainsContinuousInputDuringSaveAndFailure() async throws {
    let parent = AppStore(core: try await makeSeededInMemoryCore())
    await parent.refresh()
    let id = try #require(parent.today.tasks.first?.id)
    let overlay = parent.mainReviewTask
    overlay.open(id, from: parent, undoManager: nil) {}
    let editor = try #require(overlay.selection?.store)
    await editor.loadDetachedTaskWindow(taskID: id)
    let draft = ReviewSearchDraft()
    var committed = ""
    let binding = draft.binding(to: Binding(get: { committed }, set: { committed = $0 }), presentation: overlay)
    editor.taskDetailTitle = ""
    binding.wrappedValue = "a"
    binding.wrappedValue = "ab"
    binding.wrappedValue = "abc"
    #expect(binding.wrappedValue == "abc")
    for _ in 0..<100 where overlay.closing { try await Task.sleep(for: .milliseconds(10)) }
    #expect(committed.isEmpty)
    #expect(binding.wrappedValue == "abc")
    draft.clear()
    #expect(binding.wrappedValue.isEmpty)
    #expect(committed.isEmpty)
    editor.errorMessage = nil
    editor.taskDetailTitle = "Corrected"
    binding.wrappedValue = "abcd"
    for _ in 0..<100 where overlay.selection != nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(committed == "abcd")
    #expect(binding.wrappedValue == "abcd")
  }

  @Test func focusAnchorPreservesContentFocusEffects() throws {
    var effects: Bool?
    let renderer = ImageRenderer(content: ReviewFocusProbe { effects = $0 }.frame(width: 100, height: 100))
    _ = try #require(renderer.cgImage)
    #expect(effects == true)
  }

  private func keyView(in view: NSView) -> ReviewTaskWindowKeys.KeyView? {
    if let keyView = view as? ReviewTaskWindowKeys.KeyView { return keyView }
    return view.subviews.lazy.compactMap { keyView(in: $0) }.first
  }

  private func element(_ id: String, in node: AnyObject) -> AnyObject? {
    if node.accessibilityIdentifier?() == id { return node }
    for child in node.accessibilityChildren?() ?? [] {
      if let match = element(id, in: child as AnyObject) { return match }
    }
    return nil
  }

  @Test func nestedPresentationsKeepTheEditorOpen() async throws {
    let parent = AppStore(core: try await makeSeededInMemoryCore())
    await parent.refresh()
    let task = try #require(parent.today.tasks.first)
    let overlay = parent.mainReviewTask
    overlay.open(task.id, from: parent, undoManager: nil) {}
    let editor = try #require(overlay.selection?.store)
    editor.pendingRecurringCancelTaskID = task.id
    #expect(overlay.close() == nil)
    editor.pendingRecurringCancelTaskID = nil
    editor.pendingPermanentDeleteTask = task
    #expect(overlay.close() == nil)
    editor.pendingPermanentDeleteTask = nil
    editor.errorMessage = "An error"
    #expect(overlay.close() == nil)
    #expect(overlay.selection?.id == task.id)
    editor.errorMessage = nil
    await overlay.close()?.value
    #expect(overlay.selection == nil)
  }
}

private struct ReviewFocusProbe: View {
  let report: (Bool) -> Void
  @FocusState private var focused: Bool

  var body: some View {
    Content(report: report).modifier(ReviewFocusAnchor(focused: $focused))
  }

  private struct Content: View {
    let report: (Bool) -> Void
    @Environment(\.isFocusEffectEnabled) private var enabled

    var body: some View {
      report(enabled)
      return Color.clear
    }
  }
}

@MainActor
private final class ReviewInteractiveChildWindow: NSWindow {
  override var canBecomeKey: Bool { true }
}
