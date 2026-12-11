import LorvexCore
import SwiftUI

struct TaskWorkSessionSection: View {
  @Environment(\.undoManager) private var undoManager
  @Bindable var store: AppStore
  let task: LorvexTask
  @State private var adding = false
  @State private var sessions: [LorvexWorkSession] = []
  @State private var editing: LorvexWorkSession?
  @State private var expanded = false
  @State private var failed = false
  @State private var loading = true

  var body: some View {
    InspectorPanel(accessibilityIdentifier: "task.detail.work.panel") {
      VStack(alignment: .leading, spacing: LorvexDesign.Spacing.m) {
        HStack(alignment: .firstTextBaseline, spacing: LorvexDesign.Spacing.s) {
          Label(WorkSessionCopy.title, systemImage: "stopwatch")
            .labelStyle(.inspectorPanelTitle)
            .font(LorvexDesign.Typography.primaryEmphasis)
            .accessibilityAddTraits(.isHeader)
          Spacer()
          if !sessions.isEmpty {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              Text(
                LorvexDurationFormat.seconds(
                  sessions.filter { !$0.requiresReview }.reduce(0) {
                    $0 + $1.seconds(asOf: context.date)
                  })
              )
              .monospacedDigit()
              .font(LorvexDesign.Typography.primaryEmphasis)
            }
            .accessibilityIdentifier("task.detail.work.total")
          }
        }
        Button(WorkSessionCopy.add) { adding = true }
          .accessibilityIdentifier("task.detail.work.add")
        if loading {
          ProgressView().controlSize(.small)
        } else if failed {
          Text(WorkSessionCopy.failed).foregroundStyle(.secondary)
          Button(WorkSessionCopy.retry) { Task { await load() } }
        } else if sessions.isEmpty {
          Text(WorkSessionCopy.empty).foregroundStyle(.secondary)
          Text(WorkSessionCopy.hint).font(LorvexDesign.Typography.secondaryText).foregroundStyle(
            .secondary)
        } else {
          if sessions.contains(where: \.requiresReview) {
            Label(WorkSessionCopy.pending, systemImage: "exclamationmark.triangle")
              .foregroundStyle(LorvexDesign.Palette.warning)
            Text(WorkSessionCopy.explanation)
              .font(LorvexDesign.Typography.secondaryText).foregroundStyle(.secondary)
          }
          DisclosureGroup(WorkSessionCopy.history, isExpanded: $expanded) {
            LazyVStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
              ForEach(sessions.reversed()) { session in
                Button {
                  editing = session
                } label: {
                  WorkSessionRow(session: session, timeZone: store.logicalTimeZone)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                  WorkSessionCopy.edit + ": "
                    + WorkSessionCopy.range(session, timeZone: store.logicalTimeZone))
              }
            }
          }
        }
      }
    }
    .task(id: "\(task.id):\(store.taskDataGeneration)") { await load() }
    .sheet(isPresented: $adding) {
      WorkSessionCreateSheet(store: store, task: task, undoManager: undoManager) { Task { await load() } }
    }
    .sheet(item: $editing) { session in
      WorkSessionEditSheet(store: store, session: session, undoManager: undoManager) { Task { await load() } }
    }
  }

  private func load() async {
    do {
      let loaded = try await store.core.loadWorkSessions(taskID: task.id)
      guard !Task.isCancelled else { return }
      sessions = loaded
      failed = false
      if loaded.contains(where: \.requiresReview) { expanded = true }
      #if DEBUG
        if LorvexUIPreview.isActive {
          expanded = true
          if CommandLine.arguments.contains("-uiPreviewWorkSessionEditor") { editing = loaded.first }
        }
      #endif
    } catch {
      guard !Task.isCancelled else { return }
      failed = true
    }
    loading = false
  }
}

struct WorkSessionRow: View {
  let session: LorvexWorkSession
  let timeZone: TimeZone

  var body: some View {
    HStack(alignment: .top, spacing: LorvexDesign.Spacing.s) {
      Image(systemName: session.requiresReview ? "exclamationmark.triangle" : "clock")
        .foregroundStyle(
          session.requiresReview ? LorvexDesign.Palette.warning : LorvexDesign.Palette.accent)
      VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
        Text(WorkSessionCopy.range(session, timeZone: timeZone))
          .font(LorvexDesign.Typography.secondaryText)
        Text(userContent: LorvexListNaming.displayName(id: session.record.listId, name: session.record.listName))
          .font(LorvexDesign.Typography.tertiaryText).foregroundStyle(.secondary)
      }
      Spacer(minLength: LorvexDesign.Spacing.xs)
      Text(
        session.requiresReview
          ? WorkSessionCopy.pending : LorvexDurationFormat.seconds(session.seconds(asOf: Date()))
      )
      .font(LorvexDesign.Typography.secondaryText).monospacedDigit()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
    .padding(.vertical, LorvexDesign.Spacing.xs)
  }
}
