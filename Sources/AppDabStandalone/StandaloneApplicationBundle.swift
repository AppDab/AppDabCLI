import Foundation

public enum StandaloneApplicationBundle {
    public static var version: String {
        guard let executableURL = Bundle.main.executableURL else { return "development" }
        return version(forExecutableAt: executableURL)
    }

    static func version(forExecutableAt executableURL: URL) -> String {
        bundle(forExecutableAt: executableURL)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    }

    static func bundle(forExecutableAt executableURL: URL) -> Bundle? {
        // Homebrew launches a symlink outside the app bundle. Resolve it before reading signed metadata.
        let executableURL = executableURL.resolvingSymlinksInPath()
        let executableDirectory = executableURL.deletingLastPathComponent()
        let contents = executableDirectory.deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        guard executableDirectory.lastPathComponent == "MacOS",
              contents.lastPathComponent == "Contents",
              app.pathExtension == "app",
              let bundle = Bundle(url: app),
              bundle.executableURL?.resolvingSymlinksInPath() == executableURL
        else { return nil }
        return bundle
    }
}
