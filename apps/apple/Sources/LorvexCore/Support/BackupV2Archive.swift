import Foundation

/// Version 2 adds work history around the retained, byte-stable version-1
/// document. Old decoders remain unchanged and reject the new outer version.
enum BackupV2Archive {
  static let version = "2"
  static let member = "backup-v2.json"

  private struct Document: Codable {
    var formatVersion: String
    var backup: BackupV1Payload
    var workSessions: WorkSessionBackup
  }

  static func renderJSON(_ payload: LorvexDataExportPayload) throws -> Data {
    guard let history = payload.workSessionBackup, let tasks = payload.tasks else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Work history requires its task document")
    }
    try history.validate(taskIDs: Set(tasks.map(\.id)))
    var base = payload
    base.workSessionBackup = nil
    base.formatVersion = BackupV1Contract.formatVersion
    if base.manifest == nil {
      base.manifest = ExportPayloadManifest(formatVersion: BackupV1Contract.formatVersion,
        schemaVersion: BackupV1Contract.zipSchemaVersion, source: ExportSource(),
        entityCounts: ExportInventory.counts(for: base))
    }
    let old = try BackupV1Archive.renderJSON(base)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let result = try encoder.encode(
      Document(
        formatVersion: version, backup: JSONDecoder().decode(BackupV1Payload.self, from: old),
        workSessions: history))
    try BackupV1Contract.assertPortableOutputSize(result.count)
    return result
  }

  static func decodeJSON(_ data: Data) throws -> LorvexDataExportPayload {
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(object.keys) == ["formatVersion", "backup", "workSessions"]
    else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Invalid version-2 document inventory")
    }
    try validateHistoryInventory(object["workSessions"])
    let document = try JSONDecoder().decode(Document.self, from: data)
    guard document.formatVersion == version else {
      throw LorvexDataImporter.ImportError.incompatibleFormatVersion(
        found: document.formatVersion, supported: "1, 2")
    }
    guard let nested = object["backup"] as? [String: Any] else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Missing version-1 base document")
    }
    let bytes = try JSONSerialization.data(withJSONObject: nested, options: [.sortedKeys])
    var payload = try BackupV1Archive.decodeJSON(bytes)
    try BackupV1SingleFileInventory.validate(bytes, payload: payload)
    guard let tasks = payload.tasks else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Work history requires its task document")
    }
    try document.workSessions.validate(taskIDs: Set(tasks.map(\.id)))
    payload.formatVersion = version
    payload.workSessionBackup = document.workSessions
    return payload
  }

  private static func validateHistoryInventory(_ value: Any?) throws {
    guard let history = value as? [String: Any],
      Set(history.keys) == ["records", "tombstones", "payloadShadows"]
    else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Invalid work history inventory")
    }
    let fields: [String: Set<String>] = [
      "records": [
        "id", "taskId", "listId", "listName", "startedAt", "endedAt", "needsReview",
        "sourceDeviceId", "version", "createdAt", "updatedAt",
      ],
      "tombstones": ["entityType", "entityID", "version", "deletedAt"],
      "payloadShadows": [
        "entityType", "entityID", "baseVersion", "payloadSchemaVersion",
        "rawPayloadJSON", "sourceDeviceID", "updatedAt",
      ],
    ]
    for (category, allowed) in fields {
      guard let rows = history[category] as? [[String: Any]],
        rows.allSatisfy({ Set($0.keys).isSubset(of: allowed) })
      else {
        throw LorvexDataImporter.ImportError.inconsistentBackupContents(
          "Unknown or malformed work history field")
      }
    }
  }

  static func renderZip(
    _ payload: LorvexDataExportPayload, generatedAt: String?, appVersion: String?
  ) throws -> Data {
    let document = try renderJSON(payload)
    let manifest = ExportManifest(
      schemaVersion: version, generatedAt: generatedAt,
      appVersion: appVersion, fileCounts: [member: 1])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let bytes = try LorvexZipArchive.archive(entries: [
      .init(path: "manifest.json", data: encoder.encode(manifest)),
      .init(path: member, data: document),
    ])
    try BackupV1Contract.assertPortableOutputSize(bytes.count)
    return bytes
  }

  static func decodeZip(
    entries: [LorvexZipArchive.Entry], manifestData: Data
  ) throws -> LorvexDataExportPayload {
    let manifest = try JSONDecoder().decode(ExportManifest.self, from: manifestData)
    guard manifest.schemaVersion == version, manifest.fileCounts == [member: 1],
      Set(entries.map(\.path)) == ["manifest.json", member],
      let document = entries.first(where: { $0.path == member })
    else {
      throw LorvexDataImporter.ImportError.inconsistentBackupContents(
        "Invalid version-2 archive inventory")
    }
    return try decodeJSON(document.data)
  }
}
