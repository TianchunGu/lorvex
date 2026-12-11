import LorvexCore
import SwiftUI

struct WorkSessionIntervalEditor: View {
  @Binding var start: Date
  @Binding var end: Date
  let sessions: [LorvexWorkSession]
  let timeZone: TimeZone
  private var calendar: Calendar { LorvexDateFormatters.gregorianCalendar(timeZone: timeZone) }
  private var interval: DateInterval { DateInterval(start: start, end: max(start, end)) }
  private var crossesDay: Bool { !calendar.isDate(start, inSameDayAs: end) }

  var body: some View {
    VStack(alignment: .leading, spacing: LorvexDesign.Spacing.m) {
      HStack(spacing: LorvexDesign.Spacing.s) {
        Button(WorkSessionEditorCopy.today) { changeDay(Date()) }
          .buttonStyle(.bordered).controlSize(.small)
          .tint(calendar.isDateInToday(start) ? LorvexDesign.Palette.accent : LorvexDesign.Palette.neutral)
          .overlay {
            if calendar.isDateInToday(start) {
              RoundedRectangle(cornerRadius: LorvexDesign.Radius.s)
                .strokeBorder(LorvexDesign.Palette.accent, lineWidth: 1).allowsHitTesting(false)
            }
          }
          .accessibilityAddTraits(calendar.isDateInToday(start) ? .isSelected : [])
          .accessibilityIdentifier("work.interval.today")
        Button(WorkSessionEditorCopy.yesterday) {
          changeDay(calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        }
        .buttonStyle(.bordered).controlSize(.small)
        .tint(calendar.isDateInYesterday(start) ? LorvexDesign.Palette.accent : LorvexDesign.Palette.neutral)
        .overlay {
          if calendar.isDateInYesterday(start) {
            RoundedRectangle(cornerRadius: LorvexDesign.Radius.s)
              .strokeBorder(LorvexDesign.Palette.accent, lineWidth: 1).allowsHitTesting(false)
          }
        }
        .accessibilityAddTraits(calendar.isDateInYesterday(start) ? .isSelected : [])
        .accessibilityIdentifier("work.interval.yesterday")
        LorvexDateChip(date: start, placeholder: WorkSessionCopy.start,
          maxDate: Date(), onSet: changeDay)
          .accessibilityIdentifier("work.interval.day")
      }
      HStack(spacing: LorvexDesign.Spacing.s) {
        VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
          Text(WorkSessionCopy.start).foregroundStyle(.secondary)
          LorvexTimeChip(date: start, accessibilityIdentifier: "work.interval.start",
            accessibilityName: WorkSessionCopy.start,
            allowedRange: WorkSessionIntervalMath.startRange(interval, now: Date()), minuteAdjustment: true) {
              start = WorkSessionIntervalMath.settingEndpoint($0, edit: .start, interval: interval, now: Date()).start
            }
        }
        Text("–").foregroundStyle(.secondary)
        VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
          Text(WorkSessionCopy.end).foregroundStyle(.secondary)
          LorvexTimeChip(date: end, accessibilityIdentifier: "work.interval.end",
            accessibilityName: WorkSessionCopy.end,
            allowedRange: WorkSessionIntervalMath.endRange(interval, now: Date()), minuteAdjustment: true) {
              end = WorkSessionIntervalMath.settingEndpoint($0, edit: .end, interval: interval, now: Date()).end
            }
            .disabled(WorkSessionIntervalMath.endRange(interval, now: Date()) == nil)
        }
        Spacer(minLength: 0)
        Text(LorvexDurationFormat.seconds(max(0, end.timeIntervalSince(start))))
          .font(LorvexDesign.Typography.primaryEmphasis).monospacedDigit()
          .accessibilityIdentifier("work.interval.duration")
      }.font(LorvexDesign.Typography.secondaryText)
      if crossesDay {
        HStack {
          Text(calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
            to: calendar.startOfDay(for: end)).day == 1 ? WorkSessionEditorCopy.nextDay : WorkSessionCopy.end).foregroundStyle(.secondary)
          LorvexDateChip(date: end, placeholder: WorkSessionCopy.end,
            maxDate: Date()) { day in
              let parts = calendar.dateComponents([.hour, .minute], from: end)
              let value = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                second: 0, of: day) ?? day
              end = WorkSessionIntervalMath.settingEndpoint(value, edit: .end, interval: interval, now: Date()).end
            }.accessibilityIdentifier("work.interval.endDay")
        }
      }
      WorkSessionTimelineScrubber(start: $start, end: $end, sessions: sessions, timeZone: timeZone)
      HStack(spacing: LorvexDesign.Spacing.xs) {
        ForEach(LorvexTaskFieldChoices.lengthPresets, id: \.self) { minutes in
          Button(LorvexDurationFormat.minutes(minutes)) {
            let value = WorkSessionIntervalMath.duration(minutes, interval: interval, now: Date())
            start = value.start
            end = value.end
          }
          .buttonStyle(.bordered).controlSize(.small)
          .accessibilityIdentifier("work.interval.durationPreset")
        }
      }
    }
    .environment(\.timeZone, timeZone)
  }

  private func changeDay(_ day: Date) {
    guard calendar.startOfDay(for: day) <= calendar.startOfDay(for: Date()) else { return }
    let length = max(60, end.timeIntervalSince(start))
    let parts = calendar.dateComponents([.hour, .minute], from: start)
    let value = calendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0,
      second: 0, of: day) ?? day
    end = min(value.addingTimeInterval(length), Date())
    start = min(value, end.addingTimeInterval(-length))
  }
}
