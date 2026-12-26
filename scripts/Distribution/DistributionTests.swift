import Foundation

func tests() throws {
    var count = 0
    func check(_ name: String, _ body: () throws -> Void) throws {
        try body()
        count += 1
        print("PASS: " + name)
    }
    func rejects(_ body: () throws -> Void) throws {
        do { try body() } catch is Failure { return }
        throw Failure("Expected validation to reject the fixture.")
    }
    func profile(identifier: String = bundleID) -> [String: Any] {
        ["ExpirationDate": Date(timeIntervalSince1970: 4_070_908_800), "Platform": ["OSX"], "TeamIdentifier": [team], "ProvisionsAllDevices": true,
         "Entitlements": ["com.apple.application-identifier": team + "." + identifier, "keychain-access-groups": [team + ".*"]]]
    }
    try check("rejects profiles for another app, team, or Keychain group") {
        var wrongTeam = profile()
        wrongTeam["TeamIdentifier"] = ["ANOTHERTEAM"]
        try rejects { try validateProfile(wrongTeam) }
        for key in ["com.apple.application-identifier", "keychain-access-groups"] {
            var value = profile()
            var entitlements = value["Entitlements"] as! [String: Any]
            entitlements[key] = key == "keychain-access-groups" ? [team + ".other"] : team + ".other" as Any
            value["Entitlements"] = entitlements
            try rejects { try validateProfile(value) }
        }
    }
    try check("CLI and MCP profiles must authorize their own bundle identifiers") {
        try validateProfile(profile(identifier: mcpBundleID), identifier: mcpBundleID)
        try rejects { try validateProfile(profile(), identifier: mcpBundleID) }
        try rejects { try validateProfile(profile(identifier: mcpBundleID)) }
    }
    try check("development profiles require explicit local test mode") {
        var value = profile()
        value["ProvisionsAllDevices"] = false
        try rejects { try validateProfile(value) }
        try validateProfile(value, development: true)
    }
    try check("expired and non macOS profiles are rejected") {
        var expired = profile()
        expired["ExpirationDate"] = Date(timeIntervalSince1970: 0)
        try rejects { try validateProfile(expired, development: true) }
        var ios = profile()
        ios["Platform"] = ["iOS"]
        try rejects { try validateProfile(ios, development: true) }
    }
    try check("explicit shared group authorization is accepted") {
        var value = profile()
        var entitlements = value["Entitlements"] as! [String: Any]
        entitlements["keychain-access-groups"] = [accessGroup]
        value["Entitlements"] = entitlements
        try validateProfile(value)
    }
    try check("cask generation rejects injection and invalid checksums") {
        try rejects { _ = try renderCask(version: "1.0.0\"; system(\"bad\")", sha256: String(repeating: "a", count: 64)) }
        try rejects { _ = try renderCask(version: "1.0.0", sha256: "missing") }
        let content = try renderCask(version: "1.2.3", sha256: String(repeating: "a", count: 64))
        guard content.contains("version \"1.2.3\""), content.contains("Contents/MacOS/dab\", target: \"dab\""), content.contains(mcpExecutablePath + "\", target: \"dab-mcp\"") else { throw Failure("Missing cask release metadata.") }
    }
    try check("stages separate main executables with their own bundle metadata and profiles") {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let binary = root.appendingPathComponent("binary")
        let profileURL = root.appendingPathComponent("profile")
        try Data("fixture executable".utf8).write(to: binary)
        try Data("fixture profile".utf8).write(to: profileURL)
        let app = root.appendingPathComponent("AppDabCLI.app")
        let helper = app.appendingPathComponent(mcpBundlePath)
        try stageBundle(app, binary: binary, executable: "dab", identifier: bundleID, name: "AppDabCLI", version: "1.2.3", profile: profileURL)
        try stageBundle(helper, binary: binary, executable: "dab-mcp", identifier: mcpBundleID, name: "AppDabMCP", version: "1.2.3", profile: profileURL)
        for (bundle, identifier, executable) in [(app, bundleID, "dab"), (helper, mcpBundleID, "dab-mcp")] {
            let info = try plist(Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")))
            guard info["CFBundleIdentifier"] as? String == identifier, info["CFBundleExecutable"] as? String == executable,
                  info["CFBundleShortVersionString"] as? String == "1.2.3", info["AppDabSharedKeychain"] as? Bool == true,
                  files.fileExists(atPath: bundle.appendingPathComponent("Contents/MacOS/" + executable).path),
                  files.fileExists(atPath: bundle.appendingPathComponent("Contents/embedded.provisionprofile").path)
            else { throw Failure("Incorrect bundle layout for \(identifier).") }
        }
        let archive = root.appendingPathComponent("release.zip")
        try run(["ditto", "-c", "-k", "--keepParent", app.path, archive.path])
        try validateArchive(archive)
    }
    try check("resource bundles allow strict signing of the CLI and nested MCP app") {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let binary = root.appendingPathComponent("binary")
        let profileURL = root.appendingPathComponent("profile")
        try files.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: binary)
        try Data("fixture profile".utf8).write(to: profileURL)

        let resource = root.appendingPathComponent("Fixture.bundle")
        let manifest = resource.appendingPathComponent("Contents/Resources/PrivacyInfo.xcprivacy")
        try files.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writePlist(["CFBundleIdentifier": "app.AppDab.ResourceFixture", "CFBundlePackageType": "BNDL"], to: resource.appendingPathComponent("Contents/Info.plist"))
        try writePlist(["NSPrivacyTracking": false], to: manifest)

        let app = root.appendingPathComponent("AppDabCLI.app")
        let helper = app.appendingPathComponent(mcpBundlePath)
        try stageBundle(app, binary: binary, executable: "dab", identifier: bundleID, name: "AppDabCLI", version: "1.2.3", profile: profileURL)
        try stageBundle(helper, binary: binary, executable: "dab-mcp", identifier: mcpBundleID, name: "AppDabMCP", version: "1.2.3", profile: profileURL)
        for bundle in [helper, app] {
            try run(["codesign", "--force", "--sign", "-", "--options", "runtime", bundle.path])
            try run(["codesign", "--verify", "--strict", bundle.path])
            guard try files.contentsOfDirectory(atPath: bundle.path) == ["Contents"],
                  try Data(contentsOf: bundle.appendingPathComponent("Contents/Resources/Fixture.bundle/Contents/Resources/PrivacyInfo.xcprivacy")) == Data(contentsOf: manifest)
            else { throw Failure("Unexpected app root or missing resource bundle.") }
        }
        try run(["codesign", "--verify", "--deep", "--strict", app.path])
    }
    try check("MCP verification checks protocol, version, inventory, account IDs, and clean stdout") {
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        func fixture(extraOutput: Bool = false) throws -> URL {
            let script = root.appendingPathComponent(UUID().uuidString)
            let contents = """
            #!/bin/sh
            IFS= read -r line || exit 1
            printf '%s\\n' '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-11-25","serverInfo":{"name":"AppDabMCP","version":"1.2.3"}}}'
            IFS= read -r line || exit 1
            IFS= read -r line || exit 1
            printf '%s\\n' '{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"list_accounts"},{"name":"list_apps"},{"name":"upload_screenshot"},{"name":"download_screenshot"}]}}'
            if IFS= read -r line; then
                printf '%s\\n' '{"jsonrpc":"2.0","id":3,"result":{"structuredContent":{"data":{"accounts":[{"accountID":"fixture"}]}}}}'
                IFS= read -r line || true
            fi
            \(extraOutput ? "printf '%s\\n' unexpected" : "")
            """ + "\n"
            try contents.write(to: script, atomically: true, encoding: .utf8)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            return script
        }
        let executable = try fixture()
        try verifyMCP(executable, expectedVersion: "1.2.3")
        try verifyMCP(executable, expectedVersion: "1.2.3", expectedAccountIDs: ["fixture"])
        try rejects { try verifyMCP(executable, expectedVersion: "2.0.0") }
        try rejects { try verifyMCP(executable, expectedAccountIDs: ["different"]) }
        let extra = try fixture(extraOutput: true)
        try rejects { try verifyMCP(extra) }
    }
    try check("archive paths cannot escape the bundle") {
        for path in ["../outside", "/outside", "Other.app/file", "AppDabCLI.app/../outside"] {
            try rejects { try validateArchivePath(path) }
        }
    }
    try check("release ZIP keeps the app bundle beside the version file") {
        let temporary = try temporaryDirectory()
        defer { try? files.removeItem(at: temporary) }
        let app = temporary.appendingPathComponent("AppDabCLI.app")
        let version = temporary.appendingPathComponent("VERSION")
        try files.createDirectory(at: app, withIntermediateDirectories: true)
        let archive = temporary.appendingPathComponent("release.zip")
        try run(["ditto", "-c", "-k", "--keepParent", app.path, archive.path])
        try appendReleaseVersion("1.2.3", to: archive, in: temporary)
        try validateArchive(archive)
        let extracted = temporary.appendingPathComponent("extracted")
        try run(["ditto", "-x", "-k", archive.path, extracted.path])
        guard try files.contentsOfDirectory(atPath: extracted.path).sorted() == ["AppDabCLI.app", "VERSION"],
              try Data(contentsOf: extracted.appendingPathComponent("VERSION")) == Data("1.2.3\n".utf8)
        else { throw Failure("Unexpected release ZIP layout.") }

        try files.removeItem(at: version)
        try files.createSymbolicLink(atPath: version.path, withDestinationPath: "AppDabCLI.app")
        let unsafe = temporary.appendingPathComponent("unsafe.zip")
        try run(["ditto", "-c", "-k", "--keepParent", app.path, unsafe.path])
        try run(["zip", "-q", "-j", "-X", "-y", unsafe.path, version.path])
        try rejects { try validateArchive(unsafe) }
    }
    try check("internal resource links work and escaping links are rejected") {
        try validateArchivePath("AppDabCLI.app/Locales.bundle", link: "Contents/Resources/Locales.bundle")
        for link in ["../../outside", "/outside"] {
            try rejects { try validateArchivePath("AppDabCLI.app/Locales.bundle", link: link) }
        }
    }
    try check("ZIP metadata preserves link safety before extraction") {
        let temporary = try temporaryDirectory()
        defer { try? files.removeItem(at: temporary) }
        let app = temporary.appendingPathComponent("AppDabCLI.app")
        try files.createDirectory(at: app.appendingPathComponent("Contents/Resources/Locales.bundle"), withIntermediateDirectories: true)
        let link = app.appendingPathComponent("Locales.bundle")
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: "Contents/Resources/Locales.bundle")
        let archive = temporary.appendingPathComponent("safe.zip")
        try run(["ditto", "-c", "-k", "--keepParent", app.path, archive.path])
        try validateArchive(archive)
        try files.removeItem(at: link)
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: "../../outside")
        let unsafe = temporary.appendingPathComponent("unsafe.zip")
        try run(["ditto", "-c", "-k", "--keepParent", app.path, unsafe.path])
        try rejects { try validateArchive(unsafe) }
        try Data("invalid ZIP".utf8).write(to: unsafe)
        try rejects { try validateArchive(unsafe) }
    }
    print("\(count) distribution tests passed.")
}
