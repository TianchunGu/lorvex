import LorvexCore
import SwiftUI

enum WorkSessionEditorCopy {
  static var today: String { String(localized: "date_chip.today", defaultValue: "Today", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var yesterday: String { String(localized: "work.editor.yesterday", defaultValue: "Yesterday", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var nextDay: String { String(localized: "work.editor.nextDay", defaultValue: "+1 day", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var minusMinute: String { String(localized: "work.editor.minusMinute", defaultValue: "−1 minute", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var plusMinute: String { String(localized: "work.editor.plusMinute", defaultValue: "+1 minute", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var dragHint: String { String(localized: "work.editor.dragHint", defaultValue: "Drag to adjust · Option for 1-minute precision", table: "Localizable", bundle: LorvexL10n.bundle) }
  static var planned: String { String(localized: "work.editor.planned", defaultValue: "Planned", table: "Localizable", bundle: LorvexL10n.bundle) }
}

struct WorkSessionConflictList: View {
  let conflicts: [LorvexWorkSession]
  let timeZone: TimeZone
  var body: some View {
    if !conflicts.isEmpty {
      Label(WorkSessionCopy.overlap, systemImage: "exclamationmark.triangle")
        .font(LorvexDesign.Typography.primaryEmphasis).foregroundStyle(LorvexDesign.Palette.warning)
      LorvexScrollCapLayout(maxHeight: 96) {
        ScrollView {
          VStack(alignment: .leading, spacing: LorvexDesign.Spacing.s) {
            ForEach(conflicts) { row in
              VStack(alignment: .leading, spacing: LorvexDesign.Spacing.xs) {
                Text(userContent: row.taskTitle).lineLimit(2).help(row.taskTitle)
                Text(WorkSessionCopy.range(row, timeZone: timeZone))
                  .font(LorvexDesign.Typography.secondaryText)
              }.frame(maxWidth: .infinity, alignment: .leading)
            }
          }
        }
      }
      Text(WorkSessionCopy.explanation).font(LorvexDesign.Typography.secondaryText).foregroundStyle(.secondary)
    }
  }
}
