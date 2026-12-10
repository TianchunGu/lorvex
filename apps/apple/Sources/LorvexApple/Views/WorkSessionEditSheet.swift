import LorvexCore
import SwiftUI

struct WorkSessionEditSheet: View {
  @Bindable var store: AppStore
  let session: LorvexWorkSession
  var journalUndoManager: UndoManager?
  let saved: @MainActor () -> Void
  @Environment(\.undoManager) private var undoManager
  @Environment(\.dismiss) private var dismiss
  @State private var start: Date
  @State private var end: Date
  @State private var sessions: [LorvexWorkSession] = []
  @State private var loaded = false
  @State private var failed = false
  @State private var saving = false
  @State private var confirmDelete = false

  init(store: AppStore, session: LorvexWorkSession, undoManager: UndoManager? = nil, saved: @escaping @MainActor () -> Void) {
    self.store = store
    self.session = session
    self.journalUndoManager = undoManager
    self.saved = saved
    _start = State(initialValue: session.start)
    _end = State(initialValue: session.end ?? Date())
  }

  private var conflicts: [LorvexWorkSession] {
    WorkSessionIntervalMath.conflicts(DateInterval(start: start, end: max(start, end)), sessions: sessions, now: Date())
  }

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.l) {
      Text(WorkSessionCopy.edit).font(LorvexDesign.Typography.sectionHeader)
      Text(userContent: session.taskTitle).font(LorvexDesign.Typography.primaryEmphasis)
        .lineLimit(3).help(session.taskTitle)
      if session.requiresReview && conflicts.isEmpty {
        Label(WorkSessionCopy.pending, systemImage: "exclamationmark.triangle")
          .foregroundStyle(LorvexDesign.Palette.warning)
        Text(WorkSessionCopy.explanation).font(LorvexDesign.Typography.secondaryText)
      }
      WorkSessionIntervalEditor(start: $start, end: $end, sessions: sessions, timeZone: store.logicalTimeZone)
        .disabled(saving)
      WorkSessionConflictList(conflicts: conflicts, timeZone: store.logicalTimeZone)
      if failed {
        Text(WorkSessionCopy.failed)
        Button(WorkSessionCopy.retry) { Task { await load() } }
      } else if !loaded { ProgressView().controlSize(.small) }
      HStack {
        Button(WorkSessionCopy.delete, role: .destructive) { confirmDelete = true }
          .confirmationDialog(WorkSessionCopy.deleteQuestion, isPresented: $confirmDelete) {
            Button(WorkSessionCopy.delete, role: .destructive) {
              Task { await commit(deleting: true) }
            }
          }
        Spacer()
        Button(WorkSessionCopy.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(WorkSessionCopy.save) { Task { await commit(deleting: false) } }
          .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
          .disabled(!loaded || end < start || end > Date())
          .accessibilityIdentifier("work.edit.save")
      }
      .disabled(saving)
    }
    .padding(LorvexDesign.Spacing.l)
    .frame(width: 496)
    .interactiveDismissDisabled(saving)
    .task(id: store.taskDataGeneration) { await load() }
  }

  private func load() async {
    do {
      let rows = try await store.core.loadWorkSessions(taskID: nil)
      guard !Task.isCancelled else { return }
      sessions = rows.filter { $0.id != session.id }
      loaded = true
      failed = false
    } catch {
      guard !Task.isCancelled else { return }
      failed = true
      loaded = false
    }
  }

  private func commit(deleting: Bool) async {
    guard !saving else { return }
    saving = true
    let result = await store.performCanonicalMutation { () -> LorvexWorkSession? in
      if deleting { return try await store.core.deleteWorkSession(id: session.id) }
      if session.end != nil {
        return try await store.adjustRecordedWork(id: session.id,
          interval: DateInterval(start: start, end: end), confirmingReview: true, undoManager: journalUndoManager ?? undoManager)
      }
      return try await store.core.updateWorkSession(id: session.id, startedAt: start, endedAt: end)
    }
    guard result != nil else {
      saving = false
      return
    }
    saving = false
    saved()
    dismiss()
    await store.reconcileAfterCommittedMutation(source: "work.session.correct") {
      try await store.afterSelectedTaskMutation()
    }
  }
}
