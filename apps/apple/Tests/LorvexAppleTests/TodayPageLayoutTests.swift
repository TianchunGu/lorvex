import CoreGraphics
import Testing

@testable import LorvexApple

/// Today on macOS divides the width right of the sidebar between its column
/// and the day rail by ``TodayPageLayout``'s rules.
private func layout(
  _ areaWidth: CGFloat, inspectorOpen: Bool = false,
  before placement: TodaySchedulePlacement? = nil
) -> TodayPageLayout {
  TodayPageLayout.resolve(
    areaWidth: areaWidth, inspectorOpen: inspectorOpen, placementBeforeInspector: placement)
}

private func rail(_ width: CGFloat, shown: Bool = true) -> TodayPageLayout {
  TodayPageLayout(schedulePlacement: .besideColumn, railWidth: width, showsRail: shown)
}

struct TodayPageLayoutTests {
  @Test
  func todayKeepsTheScheduleInTheColumnWhenTheRailDoesNotFit() {
    #expect(layout(TodayPageMetrics.railThreshold - 1) == .columnOnly)
  }

  @Test(arguments: [CGFloat(885), 900, 1_000, 1_200, 1_445, 1_600, 3_000])
  func todayDividesTheAreaWithTheSharedRightColumnWidth(_ width: CGFloat) {
    let resolved = layout(width)
    let expected = MainWindowLayoutMetrics.rightColumnWidth(in: width)
    #expect(resolved == rail(expected))
    #expect(expected >= 320 && expected <= 520)
    #expect(width - expected >= TodayPageMetrics.columnMinimumFullWidth)
  }

  @Test
  func todayRailGrowsMonotonicallyBetweenItsBounds() {
    #expect(TodayPageMetrics.railThreshold == 885)
    #expect(layout(885) == rail(320))
    #expect(layout(1_200) == rail(420))
    #expect(layout(2_000) == rail(520))
    var previous: CGFloat = 0
    for width in stride(from: CGFloat(885), through: 3_000, by: 1) {
      let current = layout(width).railWidth ?? 0
      #expect(current >= previous)
      previous = current
    }
  }

  @Test(arguments: [CGFloat(600), 885, 1_200, 1_445, 2_000, 4_000])
  func todayInspectorAlwaysReplacesTheRailAndKeepsItsRestingWidth(_ width: CGFloat) {
    let hidden = layout(width, inspectorOpen: true, before: .besideColumn)
    #expect(hidden == rail(MainWindowLayoutMetrics.rightColumnWidth(in: width), shown: false))
    if width >= TodayPageMetrics.railThreshold {
      #expect(hidden.railWidth == layout(width).railWidth)
    }
  }

  @Test
  func todaySharesTheTaskReadingLimit() {
    #expect(TodayPageMetrics.columnMaxWidth == WorkspaceReviewLaneMetrics.maxWidth)
    #expect(TodayPageMetrics.columnMaxWidth == 1_180)
  }

  @Test
  func todayKeepsItsPlacementWhileTheInspectorIsOpen() {
    // A narrow window grows to fit the inspector; the growth alone would fit
    // the rail, and must not move the schedule out of the column.
    let grown = TodayPageMetrics.railThreshold + 300
    #expect(layout(grown, inspectorOpen: true, before: .inColumn) == .columnOnly)
    // Closing the inspector lets the page decide by its width again.
    #expect(layout(grown, inspectorOpen: false, before: .inColumn).schedulePlacement == .besideColumn)
    // A page that first appears with the inspector open takes the placement
    // its width fits, which it then keeps.
    #expect(layout(grown, inspectorOpen: true).schedulePlacement == .besideColumn)
    #expect(layout(TodayPageMetrics.railThreshold - 1, inspectorOpen: true) == .columnOnly)
  }
}
