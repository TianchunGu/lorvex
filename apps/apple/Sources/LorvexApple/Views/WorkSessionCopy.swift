import LorvexCore
import SwiftUI

enum WorkSessionCopy {
  static var add: String {
    String(localized: "work.add", defaultValue: "Log past work", table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var overlap: String {
    String(localized: "work.overlap", defaultValue: "Overlaps with recorded work",
      table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var saveOverlap: String {
    String(localized: "work.save_overlap", defaultValue: "Save for review", table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var title: String {
    String(
      localized: "work.title", defaultValue: "Actual time", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var empty: String {
    String(
      localized: "work.empty", defaultValue: "Not recorded", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var hint: String {
    String(
      localized: "work.hint", defaultValue: "Start a task to record the time you spend on it.",
      table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var history: String {
    String(
      localized: "work.history", defaultValue: "Work intervals", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var pending: String {
    String(
      localized: "work.pending", defaultValue: "Needs review", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var explanation: String {
    String(
      localized: "work.explanation",
      defaultValue:
        "Interrupted or overlapping intervals are excluded from totals until you correct their times.",
      table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var running: String {
    String(
      localized: "work.running", defaultValue: "Recording", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var edit: String {
    String(
      localized: "work.edit", defaultValue: "Correct interval", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var start: String {
    String(
      localized: "calendar.field.start", defaultValue: "Start", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var end: String {
    String(
      localized: "calendar.field.end", defaultValue: "End", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var save: String {
    String(
      localized: "work.save", defaultValue: "Save and confirm", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var cancel: String {
    String(
      localized: "common.cancel", defaultValue: "Cancel", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var delete: String {
    String(
      localized: "common.delete", defaultValue: "Delete", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var deleteQuestion: String {
    String(
      localized: "work.delete_question", defaultValue: "Delete this work interval?",
      table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var failed: String {
    String(
      localized: "work.failed", defaultValue: "Work history could not be loaded.",
      table: "Localizable", bundle: LorvexL10n.bundle)
  }
  static var retry: String {
    String(
      localized: "common.try_again", defaultValue: "Try Again", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var daily: String {
    String(
      localized: "work.daily", defaultValue: "Recorded time by list", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }
  static var actual: String {
    String(
      localized: "work.actual", defaultValue: "Actual", table: "Localizable",
      bundle: LorvexL10n.bundle)
  }

  static func range(_ session: LorvexWorkSession, timeZone: TimeZone) -> String {
    let start = LorvexDateFormatters.dayAndClockTime(session.start, timeZone: timeZone)
    guard let end = session.end else { return "\(start) · \(running)" }
    return "\(start) – \(LorvexDateFormatters.dayAndClockTime(end, timeZone: timeZone))"
  }
}
