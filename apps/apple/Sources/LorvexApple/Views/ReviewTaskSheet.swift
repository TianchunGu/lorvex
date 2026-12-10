import LorvexCore
import SwiftUI

/// A task opened from a journal entry owns its editor. The main window and a
/// separate Review window can both keep their original navigation and drafts.
struct ReviewTaskSheet: View {
  struct Selection: Identifiable {
    let presentationID = UUID()
    let id: LorvexTask.ID
    let store: AppStore

    @MainActor init(id: LorvexTask.ID, from parent: AppStore, undoManager: UndoManager?) {
      self.id = id
      store = parent.makeDetachedWindowStore()
      store.lists = parent.lists
      store.today = parent.today
      if let undoManager { store.reviewUndoDestination = (parent, ReviewTaskUndo(journal: undoManager)) }
    }
  }

  let selection: Selection
  let presentation: ReviewTaskPresentation
  @FocusState private var cardFocused: Bool
  @State private var loading = true

  private var store: AppStore { selection.store }

  var body: some View {
    Group {
      if loading || (presentation.closing && store.selectedTask == nil) {
        ProgressView()
      } else if store.selectedTask != nil {
        TaskDetailView(store: store, closeInspector: { presentation.close() })
          .disabled(presentation.closing)
      } else {
        HStack {
          Button(String(localized: "common.try_again", defaultValue: "Try Again",
            table: "Localizable", bundle: LorvexL10n.bundle)) { Task { await load() } }
          Button(String(localized: "common.close", defaultValue: "Close",
            table: "Localizable", bundle: LorvexL10n.bundle)) { presentation.close() }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .lorvexCard(padding: 0)
    .clipShape(RoundedRectangle(cornerRadius: LorvexDesign.Radius.card))
    .contentShape(Rectangle())
    .modifier(ReviewFocusAnchor(focused: $cardFocused))
    .onAppear { cardFocused = true }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("reviews.daily.taskDetail")
    .focusedSceneValue(\.lorvexTaskCommandContext,
      LorvexTaskCommandContext(store: store, selectionSurface: nil))
    .lorvexRecurringCancelDialog(store)
    .lorvexPermanentDeleteDialog(store)
    .lorvexErrorAlert(store)
    .task(id: selection.presentationID) {
      store.startDetachedWindowObserversIfNeeded()
      await load()
    }
    .onChange(of: store.selectedTaskHasUnsavedEditorState) { wasDirty, dirty in
      if wasDirty && !dirty { Task { await store.resumeDeferredDetachedWindowReloadIfPossible() } }
    }
    .onChange(of: store.selectedTaskID) { previous, current in
      guard previous != nil, current == nil else { return }
      presentation.close()
    }
  }

  private func load() async {
    loading = true
    await store.loadDetachedTaskWindow(taskID: selection.id)
    loading = false
  }
}

struct ReviewTaskOverlay: View {
  let selection: ReviewTaskSheet.Selection
  let presentation: ReviewTaskPresentation

  private struct Backdrop: Shape {
    let cardSize: CGSize

    func path(in rect: CGRect) -> Path {
      let card = CGRect(x: rect.midX - cardSize.width / 2, y: rect.midY - cardSize.height / 2,
        width: cardSize.width, height: cardSize.height)
      var path = Path(rect)
      path.addRoundedRect(in: card,
        cornerSize: CGSize(width: LorvexDesign.Radius.card, height: LorvexDesign.Radius.card),
        style: .continuous)
      return path
    }
  }

  var body: some View {
    GeometryReader { proxy in
      let inset = 2 * LorvexDesign.Spacing.m
      let size = CGSize(width: min(470, max(0, proxy.size.width - inset)),
        height: min(580, max(0, proxy.size.height - inset)))
      ZStack {
        Button {
          presentation.close()
        } label: {
          Backdrop(cardSize: size)
            .fill(Color(nsColor: .shadowColor).opacity(0.32), style: FillStyle(eoFill: true))
            .contentShape(Backdrop(cardSize: size), eoFill: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "common.close", defaultValue: "Close",
          table: "Localizable", bundle: LorvexL10n.bundle))
        .accessibilityIdentifier("reviews.task.backdrop")

        ReviewTaskSheet(selection: selection, presentation: presentation)
          .frame(width: size.width, height: size.height)
      }
      .background(ReviewTaskWindowKeys(presentation: presentation))
      .accessibilityElement(children: .contain)
      .accessibilityAddTraits(.isModal)
    }
  }
}
