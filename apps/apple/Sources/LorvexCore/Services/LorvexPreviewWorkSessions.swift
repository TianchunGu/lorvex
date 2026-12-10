#if DEBUG
  import Foundation
  import GRDB
  import LorvexDomain
  import LorvexWorkflow

  extension LorvexPreviewCoreFactory {
    /// Only the headless UI-preview store gets actual-work fixtures. Ordinary
    /// preview/test seeds retain their existing historical task state.
    static func seedWorkIntervals(_ core: SwiftLorvexCoreService, now: Date) async throws {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = TimeZone(identifier: previewTimezone)!
      let day = calendar.startOfDay(for: now)
      try core.withWrite { db, hlc, device in
        let samples: [(String, Int, Int)] = [
          (LorvexPreviewSeedID.agendaTask, 8 * 60 + 15, 8 * 60 + 40),
          (LorvexPreviewSeedID.agendaTask, 9 * 60, 9 * 60 + 35),
          (LorvexPreviewSeedID.venueTask, 9 * 60 + 45, 10 * 60 + 15),
        ]
        for (taskID, startMinute, endMinute) in samples {
          guard
            let row = try Row.fetchOne(
              db,
              sql: """
                SELECT t.list_id, l.name FROM tasks t JOIN lists l ON l.id = t.list_id WHERE t.id = ?
                """, arguments: [taskID])
          else { continue }
          let start = SyncTimestamp(date: day.addingTimeInterval(Double(startMinute) * 60)).asString
          let end = SyncTimestamp(date: day.addingTimeInterval(Double(endMinute) * 60)).asString
          let record = TaskWorkSessionRecord(
            id: EntityID.newEntityIDString(), taskId: taskID,
            listId: row["list_id"], listName: row["name"], startedAt: start, endedAt: end,
            needsReview: false, sourceDeviceId: device, version: hlc.nextVersionString(),
            createdAt: start, updatedAt: end)
          try db.execute(
            sql: """
              INSERT INTO task_work_sessions
                (id,task_id,list_id,list_name,started_at,ended_at,needs_review,source_device_id,version,created_at,updated_at)
              VALUES (?,?,?,?,?,?,0,?,?,?,?)
              """,
            arguments: [
              record.id, taskID, record.listId, record.listName, start, end,
              device, record.version, start, end,
            ])
          try TaskWorkSessionLifecycle.recordChange(
            db, kind: .taskWorkSession, id: record.id, before: nil)
        }
      }
    }
  }
#endif
