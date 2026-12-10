import LorvexCore
import SwiftUI

struct CalendarWorkSessionLayer: View {
  @Bindable var store: AppStore
  let day: Date
  let calendar: Calendar
  let sessions: [LorvexWorkSession]
  let hourHeight: CGFloat
  @State private var editing: LorvexWorkSession?

  var body: some View {
    TimelineView(.periodic(from: .now, by: 60)) { context in
      let blocks = WorkSessionCalendarLayout.blocks(
        on: day, calendar: calendar,
        sessions: sessions, now: context.date)
      GeometryReader { geometry in
        ZStack(alignment: .topLeading) {
          Rectangle().fill(LorvexDesign.Palette.accent.opacity(0.025)).allowsHitTesting(false)
          ForEach(blocks) { block in
            let laneWidth = geometry.size.width / CGFloat(block.laneCount)
            let top = CGFloat(block.startMinute) / 60 * hourHeight
            let minimum = hourHeight * CGFloat(CalendarGridModel.minBlockMinutes) / 60
            let height = min(
              max(minimum, CGFloat(block.endMinute - block.startMinute) / 60 * hourHeight),
              hourHeight * 24 - top)
            let color =
              block.session.requiresReview
              ? LorvexDesign.Palette.warning : LorvexDesign.Palette.accent
            intervalButton(block, width: laneWidth, height: height, color: color)
              .offset(x: CGFloat(block.lane) * laneWidth, y: top)
          }
        }
      }
    }
    .sheet(item: $editing) { session in
      WorkSessionEditSheet(store: store, session: session) {}
    }
  }
  private func intervalButton(
    _ block: WorkSessionCalendarBlock, width: CGFloat, height: CGFloat, color: Color
  ) -> some View {
    let range = WorkSessionCopy.range(block.session, timeZone: calendar.timeZone)
    let duration = LorvexDurationFormat.seconds(block.seconds)
    let hint = block.session.taskTitle + " · " + range + " · " + duration
    let state = block.session.requiresReview ? WorkSessionCopy.pending : WorkSessionCopy.actual
    let spoken = state + ": " + hint
    return Button { editing = block.session } label: {
      CalendarWorkSessionLabel(session: block.session, seconds: block.seconds,
        expanded: height >= 56, color: color)
    }
    .buttonStyle(.plain)
    .frame(width: max(0, width - LorvexDesign.Spacing.hairline), height: height)
    .clipped()
    .help(hint)
    .accessibilityLabel(spoken)
    .accessibilityIdentifier("calendar.work.interval")
  }

}

private struct CalendarWorkSessionLabel: View {
  let session: LorvexWorkSession
  let seconds: TimeInterval
  let expanded: Bool
  let color: Color

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.hairline) {
      if expanded {
        Label(WorkSessionCopy.actual, systemImage: session.requiresReview ? "exclamationmark.triangle" : "stopwatch")
          .font(LorvexDesign.Typography.tertiaryText.weight(.semibold))
        Text(userContent: session.taskTitle).font(LorvexDesign.Typography.secondaryText).lineLimit(2)
        Text(LorvexDurationFormat.seconds(seconds))
          .font(LorvexDesign.Typography.tertiaryText).monospacedDigit()
      } else {
        HStack(spacing: LorvexDesign.Spacing.xs) {
          Label(WorkSessionCopy.actual, systemImage: session.requiresReview ? "exclamationmark.triangle" : "stopwatch")
            .font(LorvexDesign.Typography.tertiaryText.weight(.semibold))
          Text(userContent: session.taskTitle).font(LorvexDesign.Typography.tertiaryText)
        }.lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, LorvexDesign.Spacing.xs)
    .padding(.vertical, LorvexDesign.Spacing.hairline)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(
      color.opacity(0.15),
      in: RoundedRectangle(cornerRadius: CalendarWeekGridMetrics.eventCornerRadius)
    )
    .overlay(alignment: .leading) {
      RoundedRectangle(cornerRadius: CalendarWeekGridMetrics.eventCornerRadius)
        .fill(color).frame(width: LorvexDesign.Spacing.xs)
    }
    .clipped()
    .foregroundStyle(.primary)
  }
}
