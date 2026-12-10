import LorvexCore
import SwiftUI
import UniformTypeIdentifiers

/// The drop target of one day column of the week grid's time axis. A task
/// dropped on it starts at the current time step under the pointer.
///
/// SwiftUI's `dropDestination` reports only whether a drag is over the view,
/// not where, so the column uses a delegate: it learns the pointer's position
/// on every update and can show the start before the drag is released. The
/// payload is read only on release, as the system allows.
struct TaskTimeDropDelegate: DropDelegate {
  /// Points per hour of the column, which turns the pointer's height into
  /// minutes.
  let hourHeight: CGFloat
  var snapMinutes: Int = CalendarGridMove.snapMinutes
  /// Called as the pointer moves over the column with the start a drop would
  /// give, and with nil when the drag leaves or ends.
  let hover: @MainActor (Int?) -> Void
  /// Called once on release with the start and the ids of the dropped tasks (a
  /// drag of a selected row carries the whole selection).
  let drop: @MainActor (Int, [LorvexTask.ID]) -> Void

  var workLaneStart: CGFloat? = nil
  var acceptsActual: @MainActor (Int) -> Bool = { _ in false }
  var actualHover: @MainActor (Int?) -> Void = { _ in }
  var actualDrop: @MainActor (Int, [LorvexTask.ID]) -> Void = { _, _ in }

  private func isActual(_ info: DropInfo) -> Bool {
    workLaneStart.map { info.location.x >= $0 } ?? false
  }

  private func updateHover(_ info: DropInfo) {
    if isActual(info) {
      hover(nil)
      actualHover(acceptsActual(startMinute(at: info.location)) ? startMinute(at: info.location) : nil)
    } else {
      actualHover(nil)
      hover(startMinute(at: info.location))
    }
  }

  func validateDrop(info: DropInfo) -> Bool {
    info.hasItemsConforming(to: [.lorvexTask])
      && (!isActual(info) || acceptsActual(startMinute(at: info.location)))
  }

  func dropEntered(info: DropInfo) {
    updateHover(info)
  }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    updateHover(info)
    if isActual(info) {
      return DropProposal(operation: acceptsActual(startMinute(at: info.location)) ? .copy : .forbidden)
    }
    return DropProposal(operation: .move)
  }

  func dropExited(info: DropInfo) {
    actualHover(nil)
    hover(nil)
  }

  func performDrop(info: DropInfo) -> Bool {
    guard validateDrop(info: info) else { return false }
    let actual = isActual(info)
    let providers = info.itemProviders(for: [.lorvexTask])
    guard let provider = providers.first else { return false }
    let start = startMinute(at: info.location)
    hover(nil)
    let hover = hover
    let drop = actual ? actualDrop : drop
    let actualHover = actualHover
    _ = provider.loadTransferable(type: LorvexTaskRef.self) { result in
      Task { @MainActor in
        // SwiftUI reports the pointer over the column once more while the drop
        // completes, which would bring the indicator back; clearing it here,
        // after those callbacks, leaves the column bare.
        hover(nil)
        actualHover(nil)
        guard case .success(let reference) = result else { return }
        drop(start, [reference].droppedTaskIDs)
      }
    }
    return true
  }

  /// The snapped minute a drop at `location` would start at. The length of the
  /// dropped task is not known until release, so the start is not held back
  /// for it here; the store keeps the task's block inside the day.
  private func startMinute(at location: CGPoint) -> Int {
    CalendarGridMove.dropStart(atY: location.y, hourHeight: hourHeight, duration: 0, snap: snapMinutes)
  }
}
