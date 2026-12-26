@testable import AppDabStandalone
import Foundation
import Testing

struct StandaloneKeychainConfigurationTests {
    @Test(arguments: [false, true], ["dab", "dab-mcp"])
    func bundleSelectionSurvivesExternalSymlinks(shared: Bool, executableName: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let relativeBundle = executableName == "dab" ? "AppDabCLI.app" : "AppDabCLI.app/Contents/Helpers/AppDabMCP.app"
        let executable = root.appendingPathComponent(relativeBundle + "/Contents/MacOS/" + executableName)
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: executable)
        let info: [String: Any] = [
            "CFBundleIdentifier": executableName == "dab" ? "app.AppDab.AppDabCLI" : "app.AppDab.AppDabCLI.MCP",
            "CFBundlePackageType": "APPL",
            "CFBundleExecutable": executableName,
            "CFBundleShortVersionString": "1.2.3",
            "AppDabSharedKeychain": shared,
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: root.appendingPathComponent(relativeBundle + "/Contents/Info.plist"))
        let bin = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let link = bin.appendingPathComponent(executableName)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "../" + relativeBundle + "/Contents/MacOS/" + executableName)
        let alias = bin.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(atPath: alias.path, withDestinationPath: executableName)

        let expected: StandaloneKeychainConfiguration = shared ? .sharedAppDab : .standalone
        for path in [executable, link, alias] {
            #expect(StandaloneKeychainConfiguration.configuration(forExecutableAt: path) == expected)
            #expect(StandaloneApplicationBundle.version(forExecutableAt: path) == "1.2.3")
        }
        let otherExecutable = executable.deletingLastPathComponent().appendingPathComponent("other")
        try Data().write(to: otherExecutable)
        #expect(StandaloneKeychainConfiguration.configuration(forExecutableAt: otherExecutable) == .standalone)
    }

    @Test func sourceExecutableIgnoresAdjacentSharedStorageMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("dab")
        try Data().write(to: executable)
        let info = try PropertyListSerialization.data(fromPropertyList: ["AppDabSharedKeychain": true], format: .xml, options: 0)
        try info.write(to: root.appendingPathComponent("Info.plist"))
        #expect(StandaloneKeychainConfiguration.configuration(forExecutableAt: executable) == .standalone)
        #expect(StandaloneApplicationBundle.version(forExecutableAt: executable) == "development")
    }
}
