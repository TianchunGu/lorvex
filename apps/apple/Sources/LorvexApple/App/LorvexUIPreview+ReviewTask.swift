#if DEBUG
  import AppKit
  import LorvexCore

  extension LorvexUIPreview {
    @MainActor
    static func captureReviewTask(store: AppStore, window: NSWindow) async {
      do {
        let task = try await store.core.createTask(
          title: "Review the workshop schedule, confirm the revised venue plan and prepare the final checklist for the team",
          notes: "Bring the updated schedule to the planning meeting.")
        for index in 1...18 {
          _ = try await store.core.addTaskChecklistItem(taskID: task.id, text: "Confirm workshop item \(index)")
        }
        store.selection = .reviews
        for mode in ReviewMode.allCases {
          store.mainReviewMode = mode
          try await Task.sleep(for: .milliseconds(500))
          let presentation = store.mainReviewTask
          presentation.open(task.id, from: store, undoManager: window.undoManager) {}
          try await Task.sleep(for: .seconds(1))
          await emitStop("reviews-\(mode.rawValue)-task")
          if mode == .daily, let root = window.contentView, let scroll = taskCardScroll(in: root) {
            let clip = scroll.contentView
            clip.scroll(to: NSPoint(x: 0, y: (scroll.documentView?.bounds.height ?? 0) * 0.55))
            scroll.reflectScrolledClipView(clip)
            try await Task.sleep(for: .milliseconds(500))
            await emitStop("reviews-daily-task-checklist")
          }
          await presentation.close()?.value
        }
      } catch {
        emit("Review task preview failed: \(error)")
      }
    }

    @MainActor
    private static func taskCardScroll(in view: NSView) -> NSScrollView? {
      if let scroll = view as? NSScrollView, abs(scroll.bounds.width - 470) < 2,
        let height = scroll.documentView?.bounds.height, height > scroll.bounds.height {
        return scroll
      }
      for child in view.subviews {
        if let scroll = taskCardScroll(in: child) { return scroll }
      }
      return nil
    }
  }
#endif
