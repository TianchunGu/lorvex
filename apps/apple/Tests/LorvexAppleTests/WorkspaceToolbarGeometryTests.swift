#if os(macOS)
import AppKit
import LorvexCore
import SwiftUI
import Testing
@testable import LorvexApple

/// Production split view and inspector in an isolated, offscreen window.
@MainActor
struct WorkspaceToolbarGeometryTests {
  @Test(.enabled(if: ProcessInfo.processInfo.environment["LORVEX_TEST_WORKSPACE_TOOLBAR"] == "1"))
  func workspaceItemsStayBeforeTheLiveInspectorDivider() async throws {
    let core = try await LorvexPreviewCoreFactory.makeUIPreviewSeeded(todaySchedule: true, plannedDay: true)
    let suite = "com.lorvex.tests.toolbarGeometry.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = AppStore(core: core, defaults: defaults)
    let calendarEvent = try await core.createCalendarEvent(
      title: "Design review", startDate: "2020-01-01", endDate: nil, startTime: "09:00",
      endTime: "10:00", allDay: false, location: nil, notes: nil)
    await store.refresh()
    let settings = AppSettingsStore(defaults: defaults)
    settings.setupCompleted = true
    let layout = MainWindowLayout()
    let host = NSHostingView(rootView: ContentView(store: store, settings: settings, layout: layout).defaultAppStorage(defaults))
    host.sceneBridgingOptions = [.toolbars]
    let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1440, height: 800),
      styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.toolbarStyle = .unified
    window.titleVisibility = .hidden
    window.contentView = host
    window.orderBack(nil)
    defer { window.close() }
    try await settle(window, store: store)
    let tasks = try await core.listTasks(status: "all", listID: nil, priority: nil, text: nil, limit: 100, offset: 0)
    let task = try #require(tasks.tasks.first)
    let otherTask = try #require(tasks.tasks.dropFirst().first)

    for page in [SidebarSelection.tasks, .calendar, .today, .habits, .reviews, .memory, .lists] {
      if page == .calendar { store.calendarPendingDayKey = "2020-01-01" }
      store.navigateToWorkspace(page)
      if page == .reviews { await store.selectReviewDay("2020-01-01") }
      try await settle(window, store: store)
      try check(window, page: page, inspector: false)
      if page == .calendar {
        let week = try #require(LorvexDateFormatters.ymdUTC.date(from: "2019-12-29"))
        try await store.refreshCalendarTimeline(anchorDate: week, dayCount: 7, ingestingEventKit: false)
        let event = try #require(store.calendarTimeline?.events.first { $0.eventID == calendarEvent.id })
        defaults.set(true, forKey: "calendar.workspace.planRail")
        try await settle(window, store: store)
        store.selectCalendarEvent(event)
        try await settle(window, store: store)
        #expect(store.inspectorCalendarEvent?.id == event.id)
        try check(window, page: page, inspector: true)
        window.setContentSize(NSSize(width: 1320, height: 800))
        try await settle(window, store: store)
        try check(window, page: page, inspector: true)
        store.dismissOpenInspector()
        try await settle(window, store: store)
        #expect(store.inspectorCalendarEvent == nil)
        try check(window, page: page, inspector: false)
        defaults.set(false, forKey: "calendar.workspace.planRail")
        window.setContentSize(NSSize(width: 1440, height: 800))
        try await settle(window, store: store)
      }
      if page == .reviews {
        for mode in [ReviewMode.weekly, .daily] {
          store.mainReviewMode = mode
          try await settle(window, store: store)
          let item = try #require(window.toolbar?.items.first {
            $0.itemIdentifier.rawValue == "reviews.mode"
          }?.view)
          let control = try #require(segmentedControl(in: item))
          #expect(control.selectedSegment == (mode == .daily ? 0 : 1),
            "The native review mode must follow programmatic navigation")
        }
      }
      if [.tasks, .calendar, .today, .habits, .reviews, .memory, .lists].contains(page) {
        if page == .habits {
          store.habits = try await core.loadHabits(date: store.logicalTodayDateString)
          store.selectedHabitID = try #require(store.orderedHabits.first).id
        } else {
          store.selectedTaskID = task.id
        }
        try await settle(window, store: store)
        try check(window, page: page, inspector: true)
        if page == .calendar {
          for selection in [otherTask.id, task.id, nil, otherTask.id, nil, task.id] {
            store.selectedTaskID = selection
            try await settle(window, store: store)
            try check(window, page: page, inspector: selection != nil)
          }
          for rail in [true, false, true] {
            defaults.set(rail, forKey: "calendar.workspace.planRail")
            try await settle(window, store: store)
            try check(window, page: page, inspector: true)
          }
        }
        window.setContentSize(NSSize(width: 1320, height: 800))
        try await settle(window, store: store)
        try check(window, page: page, inspector: true)
        let separator = try inspectorSeparator(window)
        let split = separator.splitView
        for width: CGFloat in [300, 520] {
          split.setPosition(split.bounds.width - width, ofDividerAt: separator.dividerIndex)
          try await settle(window, store: store)
          try check(window, page: page, inspector: true)
          if page == .calendar && width == 520 {
            let search = try #require(window.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first)
            #expect(search.searchField.bounds.width <= search.searchField.bounds.height + 1)
            store.beginSearch()
            try await settle(window, store: store)
            try check(window, page: page, inspector: true)
            #expect(search.searchField.currentEditor() != nil)
            #expect(search.searchField.bounds.width > search.searchField.bounds.height)
            search.endSearchInteraction()
            try await settle(window, store: store)
            try check(window, page: page, inspector: true)
          }
        }
        layout.columnVisibility = .detailOnly
        try await settle(window, store: store)
        try check(window, page: page, inspector: true)
        store.dismissOpenInspector()
        try await settle(window, store: store)
        try check(window, page: page, inspector: false)
        if page == .calendar {
          for (fraction, mode) in [(CGFloat(0.14), CalendarPresentationMode.day), (0.5, .week), (0.85, .month)] {
            try clickCalendarMode(in: window, fraction: fraction)
            try await settle(window, store: store)
            #expect(defaults.string(forKey: "calendar.workspace.mode") == mode.rawValue)
            try check(window, page: page, inspector: false)
          }
        }
        layout.columnVisibility = .all
        window.setContentSize(NSSize(width: 1440, height: 800))
      }
    }
    store.navigateToWorkspace(.calendar)
    store.calendarPendingDayKey = store.logicalTodayDateString
    try await settle(window, store: store)
    let event = try #require(store.calendarTimeline?.events.first)
    for inspectorOpen in [false, true] {
      store.selectedTaskID = inspectorOpen ? task.id : nil
      for rail in [false, true] {
        defaults.set(rail, forKey: "calendar.workspace.planRail")
        for selectedEvent in [event, nil] {
          store.selectedTaskID = inspectorOpen ? task.id : nil
          if let selectedEvent { store.selectCalendarEvent(selectedEvent) }
          else { store.clearSelectedCalendarEvent() }
          try await settle(window, store: store)
          #expect(store.inspectorCalendarEvent?.id == selectedEvent?.id)
          if selectedEvent != nil { #expect(store.selectedTaskID == nil) }
          try check(window, page: .calendar, inspector: inspectorOpen || selectedEvent != nil)
        }
      }
    }
    store.dismissOpenInspector()
    store.navigateToWorkspace(.reviews)
    for mode in [ReviewMode.daily, .weekly] {
      store.mainReviewMode = mode
      if mode == .daily { await store.selectReviewDay("2020-01-01") }
      else { await store.selectReviewWeek(of: "2020-01-01") }
      for inspectorOpen in [false, true] {
        store.selectedTaskID = inspectorOpen ? task.id : nil
        window.setContentSize(NSSize(width: 1320, height: 800))
        try await settle(window, store: store)
        if inspectorOpen {
          let separator = try inspectorSeparator(window)
          separator.splitView.setPosition(separator.splitView.bounds.width - 520, ofDividerAt: separator.dividerIndex)
          try await settle(window, store: store)
        }
        try check(window, page: .reviews, inspector: inspectorOpen)
      }
    }
    store.dismissOpenInspector()
    window.setContentSize(NSSize(width: 1440, height: 800))
    for sidebar in [NavigationSplitViewVisibility.all, .detailOnly] {
      layout.columnVisibility = sidebar
      for source in [SidebarSelection.today, .tasks, .reviews] {
        for destination in [SidebarSelection.calendar, .reviews] {
          for inspectorOpen in [false, true] {
            store.navigateToWorkspace(source)
            store.selectedTaskID = inspectorOpen ? task.id : nil
            try await settle(window, store: store)
            store.navigateToWorkspace(destination)
            try await settle(window, store: store)
            try check(window, page: destination, inspector: store.isMainInspectorOpen)
          }
        }
      }
    }
  }

  private func segmentedControl(in view: NSView) -> NSSegmentedControl? {
    if let control = view as? NSSegmentedControl { return control }
    return view.subviews.lazy.compactMap { segmentedControl(in: $0) }.first
  }

  private func clickCalendarMode(in window: NSWindow, fraction: CGFloat) throws {
    let view = try #require(window.toolbar?.items.first { $0.itemIdentifier.rawValue == "calendar.viewmode" }?.view)
    func marker(in view: NSView) -> NSView? {
      if view is WorkspaceToolbarControlMarker.MarkerView { return view }
      return view.subviews.lazy.compactMap { marker(in: $0) }.first
    }
    let visual = try #require(marker(in: view))
    let point = visual.convert(NSPoint(x: visual.bounds.width * fraction, y: visual.bounds.midY), to: nil)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
      window.sendEvent(event)
    }
  }

  private func settle(_ window: NSWindow, store: AppStore) async throws {
    var last: CGRect?
    var stable = 0
    for _ in 0..<120 {
      // NSApplication sends this between events in the regular window scene.
      window.update()
      try await Task.sleep(for: .milliseconds(50))
      guard let separator = window.toolbar?.items.first(where: {
        $0.itemIdentifier == .inspectorTrackingSeparator
      }) as? NSTrackingSeparatorToolbarItem, separator.splitView.window === window,
        separator.splitView.arrangedSubviews.count > separator.dividerIndex + 1 else { continue }
      let split = separator.splitView
      let pane = split.arrangedSubviews[separator.dividerIndex + 1]
      let rect = pane.convert(pane.bounds, to: nil)
      let open = !split.isSubviewCollapsed(pane) && rect.minX < window.contentLayoutRect.maxX - 1
      guard open == store.isMainInspectorOpen else { stable = 0; continue }
      if rect == last { stable += 1 } else { stable = 0 }
      last = rect
      if stable >= 8 { return }
    }
    Issue.record("Inspector did not settle in its current native split view")
  }

  private func inspectorSeparator(_ window: NSWindow) throws -> NSTrackingSeparatorToolbarItem {
    try #require(window.toolbar?.items.first {
      $0.itemIdentifier == .inspectorTrackingSeparator
    } as? NSTrackingSeparatorToolbarItem)
  }

  private func check(_ window: NSWindow, page: SidebarSelection, inspector: Bool) throws {
    let toolbar = try #require(window.toolbar)
    print("ITEM ORDER \(page.rawValue): \(toolbar.items.map { $0.itemIdentifier.rawValue }) centered=\(toolbar.centeredItemIdentifiers)")
    let separator = try inspectorSeparator(window)
    let split = separator.splitView
    #expect(split.window === window)
    let column = split.arrangedSubviews[separator.dividerIndex + 1]
    let right = inspector ? column.convert(column.bounds, to: nil).minX : window.contentLayoutRect.maxX
    func boundary(in view: NSView) -> NSView? {
      if view is WorkspaceToolbarBoundary.BoundaryView { return view }
      return view.subviews.lazy.compactMap { boundary(in: $0) }.first
    }
    let workspace = try #require(window.contentView.flatMap { boundary(in: $0) })
    let workspaceRect = workspace.convert(workspace.bounds, to: nil)
    // When the sidebar is hidden, the leading window controls still own a
    // strip of toolbar; centering starts after the sidebar-toggle hit target.
    let sidebarDivider = toolbar.items.firstIndex {
      $0 is NSTrackingSeparatorToolbarItem && $0.itemIdentifier != .inspectorTrackingSeparator
    }
    let leadingChrome = sidebarDivider.map { divider in
      toolbar.items[..<divider].compactMap { item -> CGFloat? in
        guard let view = item.view, view.window === window else { return nil }
        return view.convert(view.bounds, to: nil).maxX
      }.max() ?? 0
    } ?? 0
    let left = max(workspaceRect.minX, leadingChrome + LorvexDesign.Spacing.s)
    #expect(abs(workspaceRect.maxX - right) <= 1)
    var occupied: [CGRect] = []
    var frames: [String: CGRect] = [:]
    for item in toolbar.visibleItems ?? [] {
      guard let view = (item as? NSSearchToolbarItem)?.searchField ?? item.view,
        view.window === window else { continue }
      var rect = view.convert(view.bounds, to: nil)
      print("toolbar geometry \(page.rawValue) inspector=\(inspector) \(item.itemIdentifier.rawValue) \(rect) workspace=\(left)...\(right)")
      if toolbar.centeredItemIdentifiers.contains(item.itemIdentifier) {
        func marker(in view: NSView) -> NSView? {
          if view is WorkspaceToolbarControlMarker.MarkerView { return view }
          return view.subviews.lazy.compactMap { marker(in: $0) }.first
        }
        let visual = try #require(marker(in: view))
        let visualRect = visual.convert(visual.bounds, to: nil)
        print("visual mode \(visualRect), native \(rect), correction \((visual as? WorkspaceToolbarControlMarker.MarkerView)?.layoutState?.centerOffset ?? 0)")
        rect = visualRect
      }
      // Sidebar chrome is outside the workspace; every workspace item must
      // be checked even when its left edge has escaped the workspace.
      guard item.itemIdentifier.rawValue != "com.apple.SwiftUI.navigationSplitView.toggleSidebar",
        !(item is NSTrackingSeparatorToolbarItem),
        !item.itemIdentifier.rawValue.hasPrefix("NSToolbar") else { continue }
      #expect(rect.minX >= left, "\(page.rawValue): toolbar item escapes workspace left edge")
      #expect(rect.maxX <= right, "\(page.rawValue): toolbar item crosses inspector")
      for other in occupied {
        #expect(!rect.intersects(other), "\(page.rawValue): toolbar controls overlap")
      }
      occupied.append(rect)
      frames[item.itemIdentifier.rawValue] = rect
    }
    let searchRect = toolbar.visibleItems?.compactMap { $0 as? NSSearchToolbarItem }.first.map {
      $0.searchField.convert($0.searchField.bounds, to: nil)
    }
    if let searchRect {
      #expect(right - searchRect.maxX <= 24, "\(page.rawValue): search leaves trailing whitespace")
    } else if let trailing = occupied.map(\.maxX).max() {
      #expect(right - trailing <= 24, "\(page.rawValue): actions leave trailing whitespace")
    }
    if page == .calendar || page == .reviews {
      let modeID = page == .calendar ? "calendar.viewmode" : "reviews.mode"
      let mode = try #require(frames[modeID])
      let trailingIDs: Set<String> = [modeID, "calendar.planRail.toggle", "calendar.create"]
      let navigation = frames.filter { !trailingIDs.contains($0.key) }.map(\.value)
        .filter { $0 != searchRect }
      let navigationEnd = navigation.map(\.maxX).max() ?? left
      #expect(navigationEnd < mode.minX)
      let trailingStart = page == .calendar
        ? try #require(frames["calendar.planRail.toggle"]).minX : (searchRect?.minX ?? right)
      let lower = navigationEnd + LorvexDesign.Spacing.s + mode.width / 2
      let upper = trailingStart - LorvexDesign.Spacing.s - mode.width / 2
      let target = min(upper, max(lower, (left + right) / 2))
      #expect(abs(mode.midX - target) <= 0.5, "\(page.rawValue): mode did not center in its safe gap")
      if page == .calendar {
        let rail = try #require(frames["calendar.planRail.toggle"])
        let create = try #require(frames["calendar.create"])
        #expect(mode.maxX < rail.minX)
        #expect(rail.maxX <= create.minX)
        #expect(create.maxX < (searchRect?.minX ?? right))
      } else { #expect(mode.maxX < (searchRect?.minX ?? right)) }
    }
    if AppStore.searchableSelections.contains(page) {
      #expect(toolbar.visibleItems?.compactMap { $0 as? NSSearchToolbarItem }.count == 1)
    }
    if page == .calendar {
      let mode = try #require(toolbar.items.first { $0.itemIdentifier.rawValue == "calendar.viewmode" })
      #expect(toolbar.visibleItems?.contains(where: { $0 === mode }) == true)
    }
  }
}
#endif
