import LorvexCore
import SwiftUI

struct WorkSessionCreateSheet: View {
  @Bindable var store: AppStore
  let task: LorvexTask?
  let day: String?
  let saved: @MainActor () -> Void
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
    saved: @escaping @MainActor () -> Void
  ) {
    self.store = store
    self.task = task
    self.day = day
    self.saved = saved
    let range = Self.defaultRange(day: day, now: Date(), timeZone: store.logicalTimeZone)
    _start = State(initialValue: range.start)
    _end = State(initialValue: range.end)
    _selection = State(initialValue: task?.id ?? selectedTaskID)
  }

  nonisolated static func defaultRange(day: String?, now: Date, timeZone: TimeZone) -> DateInterval
  {
    let calendar = LorvexDateFormatters.gregorianCalendar(timeZone: timeZone)
    let minute = calendar.dateInterval(of: .minute, for: now)?.start ?? now
    let recent = minute.addingTimeInterval(-1800)
    guard let day,
      let midnight = PlannedDayBridge.displayDate(forLogicalDay: day, timeZone: timeZone)
    else { return DateInterval(start: recent, end: minute) }
    if calendar.isDate(midnight, inSameDayAs: minute) {
      return DateInterval(start: max(midnight, recent), end: minute)
    }
    let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: midnight) ?? midnight
    return DateInterval(
      start: min(morning, minute), end: min(morning.addingTimeInterval(1800), minute))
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
      Form {
        // native-picker-editor: historical work can start on another calendar day.
        DatePicker(WorkSessionCopy.start, selection: $start)
          .accessibilityIdentifier("work.create.start")
        // native-picker-editor: edit the end in the same product time zone.
        DatePicker(WorkSessionCopy.end, selection: $end)
          .accessibilityIdentifier("work.create.end")
      }
      if failed {
        Text(WorkSessionCopy.failed)
        Button(WorkSessionCopy.retry) { Task { await load() } }
      } else if !ready {
        ProgressView().controlSize(.small)
      }
      if !conflicts.isEmpty {
        Label(WorkSessionCopy.overlap, systemImage: "exclamationmark.triangle")
          .font(LorvexDesign.Typography.primaryEmphasis).foregroundStyle(
            LorvexDesign.Palette.warning)
        LorvexScrollCapLayout(maxHeight: 110) {
          ScrollView {
            VStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
              ForEach(conflicts) { row in
                VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
                  Text(userContent: row.taskTitle)
                  Text(WorkSessionCopy.range(row, timeZone: store.logicalTimeZone))
                    .font(LorvexDesign.Typography.secondaryText)
                }.frame(maxWidth: .infinity, alignment: .leading)
              }
            }
          }
        }
        Text(WorkSessionCopy.explanation).font(LorvexDesign.Typography.secondaryText)
      }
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
    .frame(width: 460)
    .environment(\.timeZone, store.logicalTimeZone)
    .disabled(saving)
    .interactiveDismissDisabled(saving)
    .task(id: store.taskDataGeneration) { await load() }
  }

  private var taskPicker: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
      TextField(
        String(
          localized: "tasks.search.prompt", defaultValue: "Search All Tasks",
          table: "Localizable", bundle: LorvexL10n.bundle), text: $query
      )
      .textFieldStyle(.roundedBorder)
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
        if !matches.contains(where: { $0.id == selection }) { selection = nil }
      }
    }
  }

  private func load() async {
    do {
      let all = try await store.core.loadWorkSessions(taskID: nil)
      if let day {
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
      }
      guard !Task.isCancelled else { return }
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
        _ = try await store.core.createWorkSession(
          taskID: selection, startedAt: start, endedAt: end, allowOverlap: allowOverlap)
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
