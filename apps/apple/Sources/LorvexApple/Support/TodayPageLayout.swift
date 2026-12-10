import CoreGraphics
import LorvexCore

/// The widths Today's page is built from.
enum TodayPageMetrics {
  /// The widest the column's text runs.
  static let columnMaxWidth = WorkspaceReviewLaneMetrics.maxWidth
  /// The narrowest column a rail may leave beside it: room for a task row's
  /// circle, its title, and a metadata line of a time, a list and a due date.
  static let columnMinWidth: CGFloat = 480
  /// The rail and inspector share a minimum preferred width and the same
  /// proportional width rule, so swapping them keeps the column in place.
  static let railMinWidth: CGFloat = MainWindowLayoutMetrics.inspectorIdealWidth

  /// The column's leading inset, which puts its date line on the edge every
  /// workspace title starts from.
  static let columnLeadingInset = WorkspaceHeaderTitleMetrics.titleInset
  /// The column's trailing inset beside the rail, where a divider already
  /// separates the two. Without a rail or main inspector, it matches the
  /// leading inset.
  static let columnTrailingInsetBesideRail = LorvexDesign.Spacing.xl

  /// The narrowest column beside the rail, insets included.
  static let columnMinimumFullWidth =
    columnLeadingInset + columnMinWidth + columnTrailingInsetBesideRail
  /// The narrowest area that holds the narrowest column and the narrowest rail.
  static let railThreshold =
    columnMinimumFullWidth + railMinWidth
}

/// How Today divides the width it is given: one column that holds the day's
/// schedule above its tasks, or a column that lists every task with the day
/// on a time grid in a rail beside it.
///
/// The rail stands when the area right of the sidebar fits the narrowest
/// column and the narrowest rail. Opening the inspector never moves the
/// schedule between the column and the rail, which would reorder the rows
/// under the pointer: the page keeps the placement it had before the
/// inspector opened, whatever the window does to make room for it, and
/// decides again when the inspector closes.
///
/// The inspector always stands in the rail's place, even on a wide display:
/// the column keeps its rows, and the rail keeps its width and its place on
/// the time axis off screen, so it returns as it was when the inspector closes.
struct TodayPageLayout: Equatable {
  let schedulePlacement: TodaySchedulePlacement
  /// The rail's width while the schedule stands beside the column, on screen
  /// or not; nil with the schedule in the column.
  let railWidth: CGFloat?
  /// Whether the rail is on screen.
  let showsRail: Bool

  /// The schedule in the column and no rail.
  static let columnOnly = TodayPageLayout(
    schedulePlacement: .inColumn, railWidth: nil, showsRail: false)

  /// - Parameters:
  ///   - areaWidth: the width right of the sidebar, the inspector included.
  ///   - inspectorOpen: whether the window's inspector takes part of it.
  ///   - placementBeforeInspector: the placement the page last had, which it
  ///     keeps while the inspector is open; nil when the page first appears,
  ///     where it takes the placement its width fits.
  static func resolve(
    areaWidth: CGFloat, inspectorOpen: Bool,
    placementBeforeInspector: TodaySchedulePlacement? = nil
  ) -> TodayPageLayout {
    let fitted: TodaySchedulePlacement =
      areaWidth >= TodayPageMetrics.railThreshold ? .besideColumn : .inColumn
    let placement = inspectorOpen ? placementBeforeInspector ?? fitted : fitted
    guard placement == .besideColumn else { return .columnOnly }
    // The width the rail has without the inspector, which it keeps off screen.
    let restingWidth = MainWindowLayoutMetrics.rightColumnWidth(in: areaWidth)
    return TodayPageLayout(
      schedulePlacement: .besideColumn, railWidth: restingWidth, showsRail: !inspectorOpen)
  }
}
