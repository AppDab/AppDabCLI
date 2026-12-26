import Foundation

func matches(_ value: String, _ pattern: String) -> Bool {
    // Provisioning identifiers permit a trailing wildcard, not arbitrary glob syntax.
    if pattern.hasSuffix("*") {
        return value.hasPrefix(String(pattern.dropLast()))
    }
    return value == pattern
}

func validateProfile(_ profile: [String: Any], identifier: String = bundleID, development: Bool = false, now: Date = Date()) throws {
    guard let expiry = profile["ExpirationDate"] as? Date, expiry > now else { throw Failure("Provisioning profile has expired or has no expiration date.") }
    guard (profile["Platform"] as? [String] ?? []).contains("OSX") else { throw Failure("A macOS provisioning profile is required.") }
    guard (profile["TeamIdentifier"] as? [String] ?? []).contains(team) else { throw Failure("The profile must belong to the AppDab developer team.") }
    let entitlements = profile["Entitlements"] as? [String: Any] ?? [:]
    guard matches(team + "." + identifier, entitlements["com.apple.application-identifier"] as? String ?? "") else { throw Failure("The profile does not authorize bundle identifier \(identifier).") }
    guard (entitlements["keychain-access-groups"] as? [String] ?? []).contains(where: { matches(accessGroup, $0) }) else { throw Failure("The profile does not authorize the AppDab Keychain access group.") }
    guard development || profile["ProvisionsAllDevices"] as? Bool == true else { throw Failure("A Developer ID provisioning profile is required for distribution; use --development only for local tests.") }
}

func inspect(_ app: URL, identifier: String = bundleID, executable: String = "dab") throws {
    try run(["codesign", "--verify", "--strict", app.path])
    let entitlements = try plist(run(["codesign", "--display", "--entitlements", ":-", app.path], capture: true).output)
    guard entitlements["com.apple.security.app-sandbox"] as? Bool != true else { throw Failure("The standalone package is unexpectedly sandboxed.") }
    guard entitlements["com.apple.application-identifier"] as? String == team + "." + identifier,
          entitlements["com.apple.developer.team-identifier"] as? String == team,
          entitlements["keychain-access-groups"] as? [String] == [accessGroup] else { throw Failure("Unexpected signed application identity or Keychain access groups.") }
    let info = try plist(Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")))
    guard info["CFBundleIdentifier"] as? String == identifier,
          info["CFBundleExecutable"] as? String == executable,
          info["AppDabSharedKeychain"] as? Bool == true else { throw Failure("The package does not select shared Keychain storage.") }
}

func inspectDistribution(_ app: URL) throws {
    try inspect(app.appendingPathComponent(mcpBundlePath), identifier: mcpBundleID, executable: "dab-mcp")
    try inspect(app)
    try run(["codesign", "--verify", "--deep", "--strict", app.path])
    let cli = try plist(Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")))
    let mcp = try plist(Data(contentsOf: app.appendingPathComponent(mcpBundlePath + "/Contents/Info.plist")))
    guard let version = cli["CFBundleShortVersionString"] as? String,
          mcp["CFBundleShortVersionString"] as? String == version else { throw Failure("CLI and MCP versions do not match.") }
}
