import Foundation
import GRDB
import LorvexDomain
import LorvexStore

/// A reminder time as a caller writes it, resolved to the stored UTC instant.
///
/// Two forms are accepted:
/// - An RFC 3339 date-time with `Z` or an offset (`2026-05-23T17:00:00Z`,
///   `2026-05-23T10:00:00-07:00`) names the instant itself.
/// - A date-time without an offset (`2026-05-23T10:00`, seconds optional) is a
///   time on the user's clock: the wall time in the product time zone, which
///   is the `timezone` preference, or the device's zone when none is set.
///
/// A wall time the zone skips on that day (the hour lost when clocks move
/// forward) is rejected, because no instant has that reading. A wall time
/// that occurs twice (the hour repeated when clocks move back) resolves to
/// the earlier instant.
public enum ReminderTimeInput {
  /// The canonical sync-timestamp form of the instant `raw` names. Reads the
  /// product time zone from `db` only when `raw` has no offset. Throws
  /// `StoreError.validation` for a value in neither form, and for a wall time
  /// that does not exist.
  public static func canonicalInstant(_ db: Database, raw: String) throws -> String {
    if let instant = SyncTimestampFormat.canonicalizeRfc3339Instant(raw) {
      return instant
    }
    guard let wallTime = LocalWallTime(raw) else {
      throw StoreError.validation(
        "Invalid reminder time '\(raw)'. Use the local date and time as YYYY-MM-DDTHH:MM "
          + "(e.g. 2025-12-01T09:00), or an RFC 3339 date-time with Z or an offset "
          + "(e.g. 2025-12-01T17:00:00Z).")
    }
    let zoneName = try WorkflowTimezone.anchoredTimezoneName(db)
    guard let zone = Timezone.parseTimezoneName(zoneName) else {
      throw StoreError.validation("The time zone '\(zoneName)' is not a known zone.")
    }
    guard let instant = wallTime.instant(in: zone) else {
      throw StoreError.validation(
        "The reminder time '\(raw)' does not exist in \(zoneName): the clocks skip it on that "
          + "day. Choose a time outside the skipped hour.")
    }
    return SyncTimestampFormat.formatSyncTimestamp(instant)
  }
}
