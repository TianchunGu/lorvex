import CloudKit
import Foundation
import LorvexCore
import Testing
import LorvexCloudSync

@testable import LorvexApple

// MARK: - Factory wiring

@Test
func factoryBuildsAControllerForAnEnvelopeCoreInEveryMode() throws {
  let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent("lorvex-factory-\(UUID().uuidString)", isDirectory: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let controller = AppCoreFactory.makeCloudSyncController(
    core: try SwiftLorvexCoreService.inMemory(), stateDirectoryOverride: directory)
  #expect(controller != nil)
}

@Test
func envVarOverridesBeatsPersistentSetting() {
  // env "live" beats stored .off
  let mode1 = CloudSyncFactory.resolveMode(
    persistedMode: .off,
    environment: ["LORVEX_CLOUD_SYNC": "live"]
  )
  #expect(mode1 == .live)

  // absent env key falls back to stored mode
  let mode2 = CloudSyncFactory.resolveMode(persistedMode: .live, environment: [:])
  #expect(mode2 == .live)

  // any other env value → .off
  let mode3 = CloudSyncFactory.resolveMode(
    persistedMode: .live,
    environment: ["LORVEX_CLOUD_SYNC": "bogus"]
  )
  #expect(mode3 == .off)
}

// MARK: - AppSettingsStore persists cloud sync mode

@Test
@MainActor
func appSettingsStoreDefaultsCloudSyncModeToOff() {
  let suiteName = "test.cloudSyncMode.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suiteName)!
  defer { defaults.removePersistentDomain(forName: suiteName) }
  let settings = AppSettingsStore(defaults: defaults, environment: [:])
  #expect(settings.cloudSyncMode == .off)
}

@Test
@MainActor
func appSettingsStoreRoundTripsPersistenceForCloudSyncMode() {
  let suiteName = "test.cloudSyncMode.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suiteName)!
  defer { defaults.removePersistentDomain(forName: suiteName) }
  do {
    let settings = AppSettingsStore(defaults: defaults, environment: [:])
    settings.cloudSyncMode = .live
    #expect(settings.cloudSyncMode == .live)
  }
  // Re-initialise from the same defaults to verify persistence.
  let settings2 = AppSettingsStore(defaults: defaults, environment: [:])
  #expect(settings2.cloudSyncMode == .live)
}

#if os(macOS)
  @Test
  func unentitledMacProcessSkipsCKContainerLookupSafely() async throws {
    let status = try await LiveCloudKitAccountStatusChecker().checkAccountStatus()
    #expect(status == .couldNotDetermine)
    let accountID = await CloudKitUserRecordAccountIdentifier().currentAccountIdentifier()
    #expect(accountID == nil)
  }
#endif

@Test
@MainActor
func storeWithUnavailableCloudKitIgnoresTurnOnAndResetsPersistedMode() throws {
  let suiteName = "test.cloudSyncUnavailable.\(UUID().uuidString)"
  let defaults = UserDefaults(suiteName: suiteName)!
  defer { defaults.removePersistentDomain(forName: suiteName) }

  let settings = AppSettingsStore(defaults: defaults, environment: [:])
  settings.cloudSyncMode = .live

  let store = AppStore(
    core: try SwiftLorvexCoreService.inMemory(),
    cloudSyncMode: .off,
    isCloudKitSyncAvailable: false,
    defaults: defaults)
  store.turnOnCloudSync(settings: settings)

  #expect(settings.cloudSyncMode == .off)
  #expect(store.cloudSyncMode == .off)
}
