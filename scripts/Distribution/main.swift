import Foundation

let usage = """
Usage:
  scripts/package_cli.sh --version VERSION --identity ID --profile PATH --mcp-profile PATH [--output DIR]
    [--binary PATH --mcp-binary PATH] [--development] [--notary-profile NAME] [--notary-keychain PATH]
  scripts/generate_homebrew_cask.sh --version VERSION --archive PATH --output PATH
  scripts/verify_keychain_access.sh --app PATH [--previous-app PATH] [--allow-empty]
  scripts/test_mcp_stdio.sh --executable PATH [--expected-version VERSION]
  scripts/test_distribution.sh

Packaging signs both universal executables in one app distribution. Add --notary-profile to notarize before distribution.
--development permits local development signing only. Output files are never overwritten.
Cask generation requires a signed archive with a stapled notarization ticket.
Keychain verification reads accounts without printing credentials or changing the store.
"""

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard let command = arguments.first else { throw Failure(usage) }
    let rest = Array(arguments.dropFirst())
    if rest == ["--help"] || command == "--help" {
        print(usage)
    } else {
        switch command {
        case "package": try package(Options(rest, required: ["--version", "--identity", "--profile", "--mcp-profile"], optional: ["--output", "--binary", "--mcp-binary", "--notary-profile", "--notary-keychain"], flags: ["--development"]))
        case "cask": try cask(Options(rest, required: ["--version", "--archive", "--output"]))
        case "verify": try verify(Options(rest, required: ["--app"], optional: ["--previous-app"], flags: ["--allow-empty"]))
        case "mcp":
            let options = try Options(rest, required: ["--executable"], optional: ["--expected-version"])
            try verifyMCP(options.url("--executable"), expectedVersion: options.values["--expected-version"])
        case "test":
            guard rest.isEmpty else { throw Failure(usage) }
            try tests()
        default: throw Failure(usage)
        }
    }
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
