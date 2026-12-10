import LorvexCore
import SwiftUI

struct WorkSessionEditSheet: View {
  @Bindable var store: AppStore
  let session: LorvexWorkSession
  let saved: @MainActor () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var start: Date
  @State private var end: Date
  @State private var saving = false
  @State private var confirmDelete = false

  init(store: AppStore, session: LorvexWorkSession, saved: @escaping @MainActor () -> Void) {
    self.store = store
    self.session = session
    self.saved = saved
    _start = State(initialValue: session.start)
    _end = State(initialValue: session.end ?? Date())
  }

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.l) {
      Text(WorkSessionCopy.edit).font(LorvexDesign.Typography.sectionHeader)
      Text(userContent: session.taskTitle).font(LorvexDesign.Typography.primaryEmphasis)
        .lineLimit(3).help(session.taskTitle)
      if session.requiresReview {
        Label(WorkSessionCopy.pending, systemImage: "exclamationmark.triangle")
          .foregroundStyle(LorvexDesign.Palette.warning)
        Text(WorkSessionCopy.explanation).font(LorvexDesign.Typography.secondaryText)
      }
      Form {
        // native-picker-editor: an explicit interval correction edits both date and time.
        DatePicker(WorkSessionCopy.start, selection: $start)
          .accessibilityIdentifier("work.edit.start")
        // native-picker-editor: the end uses the same product timezone as its start.
        DatePicker(WorkSessionCopy.end, selection: $end)
          .accessibilityIdentifier("work.edit.end")
      }
      .environment(\.timeZone, store.logicalTimeZone)
      .disabled(saving)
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
          .disabled(end < start || end > Date())
          .accessibilityIdentifier("work.edit.save")
      }
      .disabled(saving)
    }
    .padding(LorvexDesign.Spacing.l)
    .frame(width: 440)
    .interactiveDismissDisabled(saving)
  }

  private func commit(deleting: Bool) async {
    guard !saving else { return }
    saving = true
    let result = await store.performCanonicalMutation {
      if deleting { return try await store.core.deleteWorkSession(id: session.id) }
      return try await store.core.updateWorkSession(id: session.id, startedAt: start, endedAt: end)
    }
    guard result != nil else {
      saving = false
      return
    }
    await store.reconcileAfterCommittedMutation(source: "work.session.correct") {
      try await store.afterSelectedTaskMutation()
    }
    saved()
    dismiss()
  }
}
