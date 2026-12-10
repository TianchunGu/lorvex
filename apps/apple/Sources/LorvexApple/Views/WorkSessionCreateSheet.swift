import LorvexCore
import SwiftUI

struct WorkSessionCreateSheet: View {
  @Bindable var store: AppStore
  let task: LorvexTask?
  let day: String?
  let initialInterval: DateInterval?
  var journalUndoManager: UndoManager?
  let saved: @MainActor () -> Void
  @Environment(\.undoManager) private var undoManager
  @FocusState private var searchFocused: Bool
  @State private var seededDefault = false
  @Environment(\.dismiss) private var dismiss
  @State private var start: Date
  @State private var end: Date
  @State private var selection: String?
  @State private var query = ""
  @State private var choices: [WorkSessionTaskChoice] = []
  @State private var sessions: [LorvexWorkSession] = []
  @State private var ready = false
  @State private var failed = false
  @State private var saving = false
  @State private var confirming = false

  init(
    store: AppStore, task: LorvexTask? = nil, day: String? = nil, selectedTaskID: String? = nil,
    initialInterval: DateInterval? = nil, undoManager: UndoManager? = nil,
    saved: @escaping @MainActor () -> Void
  ) {
    self.store = store
    self.task = task
    self.day = day
    self.saved = saved
    self.initialInterval = initialInterval
    self.journalUndoManager = undoManager
    let range = initialInterval ?? Self.defaultRange(day: day, now: Date(), timeZone: store.logicalTimeZone)
    _start = State(initialValue: range.start)
    _end = State(initialValue: range.end)
    _selection = State(initialValue: task?.id ?? selectedTaskID)
  }

  nonisolated static func defaultRange(day: String?, now: Date, timeZone: TimeZone) -> DateInterval
  {
    WorkSessionIntervalMath.defaultRange(day: day, now: now, timeZone: timeZone)
  }

  private var conflicts: [LorvexWorkSession] {
    let now = Date()
    return sessions.filter { $0.overlaps(start: start, end: end, now: now) }
  }

  private var matches: [WorkSessionTaskChoice] {
    Self.matchingChoices(choices, query: query)
  }

  nonisolated static func matchingChoices(
    _ choices: [WorkSessionTaskChoice], query: String,
    inboxName: String = LorvexListNaming.localizedInboxName
  ) -> [WorkSessionTaskChoice] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !term.isEmpty else { return choices }
    return choices.filter { choice in
      choice.title.containsSearchTerm(term)
        || LorvexListNaming.matchNames(id: choice.listID, name: choice.listName, inboxName: inboxName)
          .contains { $0.containsSearchTerm(term) }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.l) {
      Text(WorkSessionCopy.add).font(LorvexDesign.Typography.sectionHeader)
      if let task {
        Text(userContent: task.title).font(LorvexDesign.Typography.primaryEmphasis)
          .lineLimit(3).help(task.title)
      } else {
        taskPicker
      }
      WorkSessionIntervalEditor(start: $start, end: $end, sessions: sessions, timeZone: store.logicalTimeZone)
        .disabled(!ready)
      if failed {
        Text(WorkSessionCopy.failed)
        Button(WorkSessionCopy.retry) { Task { await load() } }
      } else if !ready {
        ProgressView().controlSize(.small)
      }
      WorkSessionConflictList(conflicts: conflicts, timeZone: store.logicalTimeZone)
      HStack {
        Spacer()
        Button(WorkSessionCopy.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(
          String(
            localized: "common.save", defaultValue: "Save", table: "Localizable",
            bundle: LorvexL10n.bundle)
        ) {
          if conflicts.isEmpty {
            Task { await commit(allowOverlap: false) }
          } else {
            confirming = true
          }
        }
        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        .disabled(!ready || selection == nil || end <= start || end > Date())
        .accessibilityIdentifier("work.create.save")
        .confirmationDialog(WorkSessionCopy.overlap, isPresented: $confirming) {
          Button(WorkSessionCopy.saveOverlap) { Task { await commit(allowOverlap: true) } }
          Button(WorkSessionCopy.cancel, role: .cancel) {}
        }
      }
    }
    .padding(LorvexDesign.Spacing.l)
    .frame(width: 496)
    .environment(\.timeZone, store.logicalTimeZone)
    .disabled(saving)
    .interactiveDismissDisabled(saving)
    .task(id: "\(store.taskDataGeneration):\(WorkSessionIntervalMath.dayKey(start, timeZone: store.logicalTimeZone))") { await load() }
    .onAppear { if task == nil { searchFocused = true } }
  }

  private var taskPicker: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
      TextField(
        String(
          localized: "tasks.search.prompt", defaultValue: "Search All Tasks",
          table: "Localizable", bundle: LorvexL10n.bundle), text: $query
      )
      .textFieldStyle(.roundedBorder)
      .focused($searchFocused)
      .lorvexSingleLine($query)
      .accessibilityIdentifier("work.create.search")
      List(matches, selection: $selection) { choice in
        VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
          Text(userContent: choice.title).lineLimit(2).help(choice.title)
          Text(userContent: LorvexListNaming.displayName(id: choice.listID, name: choice.listName)).foregroundStyle(.secondary)
            .font(LorvexDesign.Typography.tertiaryText)
        }.tag(choice.id)
      }
      .overlay {
        if ready && matches.isEmpty {
          LorvexEmptyStatePanel(
            title: String(
              localized: "command_palette.empty.no_results", defaultValue: "No results",
              table: "Localizable", bundle: LorvexL10n.bundle), message: "",
            systemImage: "magnifyingglass", tint: .secondary, style: .inline
          ) { EmptyView() }
        }
      }
      .frame(height: 126)
      .accessibilityIdentifier("work.create.tasks")
      .onChange(of: query) {
        if !matches.contains(where: { $0.id == selection }) { selection = matches.first?.id }
      }
    }
  }

  private func load() async {
    do {
      let all = try await store.core.loadWorkSessions(taskID: nil)
      let workingHours = await store.loadWorkingHoursPreference()
      let currentDay = WorkSessionIntervalMath.dayKey(start, timeZone: store.logicalTimeZone)
      let day = currentDay
      let evidence = try await store.core.loadDaySummary(date: day)
      let done =
        evidence.hiddenCompletedCount > 0
        ? try await store.core.loadCompletedReviewTasks(in: .day(day)) : evidence.topCompleted
      var related = Set(done.map(\.id) + evidence.unfinishedTasks.map(\.id))
      if let bounds = PlannedDayBridge.instantRange(
        fromLogicalDay: day, throughLogicalDay: day,
        timezoneName: store.logicalTimeZone.identifier)
      {
        let now = Date()
        related.formUnion(
          all.filter { $0.start < bounds.endExclusive && ($0.end ?? now) > bounds.start }
            .map(\.record.taskId))
      }
      let allChoices = try await store.core.loadWorkSessionTaskChoices()
      guard !Task.isCancelled else { return }
      choices =
        allChoices.filter { related.contains($0.id) }
        + allChoices.filter { !related.contains($0.id) }
      if let selection, !choices.contains(where: { $0.id == selection }) { self.selection = nil }
      guard !Task.isCancelled else { return }
      if !seededDefault {
        if initialInterval == nil {
          let value = WorkSessionIntervalMath.defaultRange(day: self.day, now: Date(),
            timeZone: store.logicalTimeZone, sessions: all,
            workStartMinute: lorvexMinutesSinceMidnight(workingHours.start) ?? 540)
          start = value.start
          end = value.end
        }
        seededDefault = true
      }
      sessions = all
      ready = true
      failed = false
    } catch {
      guard !Task.isCancelled else { return }
      ready = false
      failed = true
    }
  }

  private func commit(allowOverlap: Bool) async {
    guard !saving, let selection else { return }
    saving = true
    let committed = await store.performCanonicalMutation {
      do {
        _ = try await store.createRecordedWork(taskID: selection,
          interval: DateInterval(start: start, end: end), allowOverlap: allowOverlap,
          undoManager: journalUndoManager ?? undoManager)
        return true
      } catch LorvexCoreError.validation(field: "allow_overlap", message: _) {
        // A write on another surface can introduce a conflict after the sheet loaded.
        // Reload the warning and let the person decide on the current intervals.
        return false
      }
    }
    saving = false
    guard committed == true else {
      await load()
      return
    }
    dismiss()
    saved()
    await store.reconcileAfterCommittedMutation(source: "work.session.create") {
      try await store.afterSelectedTaskMutation()
    }
  }
}
