import LorvexCore
import SwiftUI

struct WorkSessionDayPanel: View {
  @Environment(\.undoManager) private var undoManager
  @Bindable var store: AppStore
  let date: String
  @State private var summary: WorkSessionDaySummary?
  @State private var adding = false
  @State private var failed = false
  @State private var editing: LorvexWorkSession?

  var body: some View {
    InspectorPanel(accessibilityIdentifier: "reviews.daily.work.panel") {
      VStack(alignment: .leading, spacing: LorvexDesign.Spacing.m) {
        HStack {
          Label(WorkSessionCopy.daily, systemImage: "chart.bar.xaxis")
            .font(LorvexDesign.Typography.primaryEmphasis).accessibilityAddTraits(.isHeader)
          Spacer()
          Button(WorkSessionCopy.add) { adding = true }
            .accessibilityIdentifier("reviews.daily.work.add")
          if let summary, !summary.sessions.isEmpty {
            Text(LorvexDurationFormat.seconds(summary.totalSeconds))
              .font(LorvexDesign.Typography.primaryEmphasis).monospacedDigit()
          }
        }
        if failed {
          Text(WorkSessionCopy.failed).foregroundStyle(.secondary)
          Button(WorkSessionCopy.retry) { Task { await load() } }
        } else if let summary {
          if summary.sessions.isEmpty { Text(WorkSessionCopy.empty).foregroundStyle(.secondary) }
          if summary.pendingReviewCount > 0 {
            Label(WorkSessionCopy.pending, systemImage: "exclamationmark.triangle")
              .foregroundStyle(LorvexDesign.Palette.warning)
            Text(WorkSessionCopy.explanation).font(LorvexDesign.Typography.secondaryText)
              .foregroundStyle(.secondary)
          }
          ForEach(summary.lists) { item in
            DisclosureGroup {
              ForEach(item.sessions) { session in
                Button {
                  editing = session
                } label: {
                  VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
                    Text(userContent: session.taskTitle).font(LorvexDesign.Typography.primaryText)
                    WorkSessionRow(session: session, timeZone: store.logicalTimeZone)
                  }
                }.buttonStyle(.plain)
              }
            } label: {
              VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
                HStack {
                  Text(userContent: LorvexListNaming.displayName(id: item.id, name: item.name))
                  Spacer()
                  Text(LorvexDurationFormat.seconds(item.seconds)).monospacedDigit()
                  if let share = item.share {
                    Text(share.formatted(.percent.precision(.fractionLength(1))))
                      .foregroundStyle(.secondary).monospacedDigit()
                  }
                }
                if let share = item.share {
                  LorvexProgressBar(value: share).accessibilityHidden(true)
                }
              }
            }
          }
        } else {
          ProgressView().controlSize(.small)
        }
      }
    }
    .task(id: "\(date):\(store.taskDataGeneration):\(store.reviewReadGeneration)") {
      await load()
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(60)) } catch { return }
        await load()
      }
    }
    .sheet(isPresented: $adding) {
      WorkSessionCreateSheet(store: store, day: date, undoManager: undoManager) { Task { await load() } }
    }
    .sheet(item: $editing) { session in
      WorkSessionEditSheet(store: store, session: session, undoManager: undoManager) { Task { await load() } }
    }
  }

  private func load() async {
    do {
      let loaded = try await store.core.loadWorkSessionSummary(date: date)
      guard !Task.isCancelled else { return }
      summary = loaded
      failed = false
    } catch {
      guard !Task.isCancelled else { return }
      failed = true
    }
  }
}
