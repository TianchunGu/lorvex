import Testing

@testable import LorvexCore

/// The sandbox detector prefers the process's signed `com.apple.security.app-sandbox`
/// entitlement and only falls back to `APP_SANDBOX_CONTAINER_ID` when the
/// entitlement can't be read. The env-var-only cases stand in for that fallback
/// (a `swift test` process is unsigned, so the real entitlement read returns
/// `nil`); the entitlement-seam cases prove the signed entitlement is the
/// authority and overrides the env var either way.
struct AppSandboxEnvironmentTests {
  @Test("mobile Apple platforms are always treated as sandboxed")
  func mobileApplePlatformsFailClosed() {
    #expect(AppSandboxEnvironment.isSandboxed(
      environment: [:],
      platformRequiresSandbox: true,
      signedEntitlement: { false }))
  }

  @Test("sandboxed when APP_SANDBOX_CONTAINER_ID is set (entitlement unreadable)")
  func sandboxedWhenContainerIDPresent() {
    #expect(AppSandboxEnvironment.isSandboxed(
      environment: ["APP_SANDBOX_CONTAINER_ID": "com.lorvex.apple"],
      signedEntitlement: { nil }))
  }

  @Test("not sandboxed when the environment carries no container id (entitlement unreadable)")
  func notSandboxedWhenContainerIDAbsent() {
    #expect(!AppSandboxEnvironment.isSandboxed(environment: [:], signedEntitlement: { nil }))
  }

  @Test("not sandboxed when the container id is present but empty")
  func notSandboxedWhenContainerIDEmpty() {
    #expect(!AppSandboxEnvironment.isSandboxed(
      environment: ["APP_SANDBOX_CONTAINER_ID": ""],
      signedEntitlement: { nil }))
  }

  @Test("ignores unrelated environment entries")
  func ignoresUnrelatedEntries() {
    #expect(!AppSandboxEnvironment.isSandboxed(
      environment: ["LORVEX_APPLE_DB_PATH": "/tmp/x.db"],
      signedEntitlement: { nil }))
  }

  @Test("a true signed entitlement is authoritative even with no container id")
  func signedEntitlementTrueWinsOverMissingEnv() {
    #expect(AppSandboxEnvironment.isSandboxed(environment: [:], signedEntitlement: { true }))
  }

  @Test("a false signed entitlement overrides a spoofed container id")
  func signedEntitlementFalseOverridesEnv() {
    // The env var claims sandboxed, but the real signed entitlement says
    // otherwise — the entitlement authority must win, so the storage policy
    // can't be forced by an injected variable.
    #expect(!AppSandboxEnvironment.isSandboxed(
      environment: ["APP_SANDBOX_CONTAINER_ID": "com.lorvex.apple"],
      signedEntitlement: { false }))
  }

  @Test("mobile Apple platforms skip macOS signing entitlement check for App Group")
  func mobilePlatformsAllowAppGroupWithoutMacSigningCheck() {
    #expect(AppSandboxEnvironment.isEntitledToAppGroup(
      LorvexProductMetadata.appGroupIdentifier,
      platformRequiresEntitlementCheck: false,
      teamIdentifier: nil,
      entitledGroups: []))
  }

  @Test("macOS allows App Group only when a stable team identifier and matching group exist")
  func macOSRequiresTeamIdentifierAndGroup() {
    let groupID = LorvexProductMetadata.appGroupIdentifier
    #expect(AppSandboxEnvironment.isEntitledToAppGroup(
      groupID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "VP5XSC3VN6",
      entitledGroups: [groupID]))
    #expect(!AppSandboxEnvironment.isEntitledToAppGroup(
      groupID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: nil,
      entitledGroups: [groupID]))
    #expect(!AppSandboxEnvironment.isEntitledToAppGroup(
      groupID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "  ",
      entitledGroups: [groupID]))
    #expect(!AppSandboxEnvironment.isEntitledToAppGroup(
      groupID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "not set",
      entitledGroups: [groupID]))
    #expect(!AppSandboxEnvironment.isEntitledToAppGroup(
      groupID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "VP5XSC3VN6",
      entitledGroups: ["group.com.example.other"]))
  }

  #if os(macOS)
    @Test("unsigned macOS test process resolves entitledAppGroupContainerURL to nil")
    func unsignedMacProcessHasNoEntitledAppGroupContainer() {
      #expect(AppSandboxEnvironment.entitledAppGroupContainerURL(
        for: LorvexProductMetadata.appGroupIdentifier) == nil)
    }

    @Test("unsigned macOS test process is not entitled to CloudKit container")
    func unsignedMacProcessHasNoCloudKitEntitlement() {
      #expect(!AppSandboxEnvironment.isEntitledToCloudKitContainer())
    }
  #endif

  @Test("mobile Apple platforms skip macOS signing check for CloudKit container")
  func mobilePlatformsAllowCloudKitWithoutMacSigningCheck() {
    #expect(AppSandboxEnvironment.isEntitledToCloudKitContainer(
      LorvexProductMetadata.cloudKitContainerIdentifier,
      platformRequiresEntitlementCheck: false,
      teamIdentifier: nil,
      entitledContainers: [],
      entitledServices: []))
  }

  @Test("macOS allows CloudKit only when team ID, container ID, and CloudKit service all match")
  func macOSRequiresTeamContainerAndCloudKitService() {
    let containerID = LorvexProductMetadata.cloudKitContainerIdentifier
    #expect(AppSandboxEnvironment.isEntitledToCloudKitContainer(
      containerID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "VP5XSC3VN6",
      entitledContainers: [containerID],
      entitledServices: ["CloudKit"]))
    #expect(!AppSandboxEnvironment.isEntitledToCloudKitContainer(
      containerID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: nil,
      entitledContainers: [containerID],
      entitledServices: ["CloudKit"]))
    #expect(!AppSandboxEnvironment.isEntitledToCloudKitContainer(
      containerID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "not set",
      entitledContainers: [containerID],
      entitledServices: ["CloudKit"]))
    #expect(!AppSandboxEnvironment.isEntitledToCloudKitContainer(
      containerID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "VP5XSC3VN6",
      entitledContainers: ["iCloud.com.example.other"],
      entitledServices: ["CloudKit"]))
    #expect(!AppSandboxEnvironment.isEntitledToCloudKitContainer(
      containerID,
      platformRequiresEntitlementCheck: true,
      teamIdentifier: "VP5XSC3VN6",
      entitledContainers: [containerID],
      entitledServices: ["CloudDocuments"]))
  }
}
