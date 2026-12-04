import AppDabAutomation
@testable import AppDabCLIKit
import AppDabServices
import Testing

struct TestFlightReadCommandTests {
    @Test func detailsUseOnlyAccountAndResourceIdentifiers() throws {
        let parser = CLIParser()
        let build = try parser.parse(["builds", "get", "--build-id", "build", "--account-id", "account"])
        let feedback = try parser.parse([
            "testflight", "feedback", "get", "--submission-id", "submission", "--account-id", "account",
        ])
        #expect(build.actionID == .getBuild)
        #expect(feedback.actionID == .getTestFlightScreenshotFeedback)
    }

    @Test(arguments: [false, true])
    func rendersTestFlightSectionWhenDetailsArePresent(hasDetails: Bool) {
        let detail = TestFlightBuildDetail(appID: "owning-app", localizations: [], bundles: [])
        let build = BuildSummary(
            buildID: "build", version: "12", platform: "iOS", processingState: nil,
            uploadedDate: nil, expirationDate: nil, expired: nil, testFlight: hasDetails ? detail : nil,
        )

        let output = BuildTextRenderer().render(build, style: .init(supportsColor: false))
        #expect(output.contains("Build ID"))
        #expect(output.contains("TestFlight") == hasDetails)
        #expect(output.contains("owning-app") == hasDetails)
    }

    @Test func feedbackListRequiresAnAppID() throws {
        let parser = CLIParser()
        let arguments = ["testflight", "feedback", "list", "--account-id", "account"]
        #expect(throws: CLIUsageError.self) { try parser.parse(arguments) }
        #expect(try parser.parse(arguments + ["--app-id", "app"]).actionID == .listTestFlightScreenshotFeedback)
    }

    @Test(arguments: ["get", "log"])
    func crashDetailsRequireAnAppID(command: String) throws {
        let arguments = ["testflight", "crashes", command, "--account-id", "account", "--submission-id", "report"]
        #expect(throws: CLIUsageError.self) { try CLIParser().parse(arguments) }
        let invocation = try CLIParser().parse(arguments + ["--app-id", "app"])
        #expect(invocation.actionID == (command == "get" ? .getTestFlightCrashFeedback : .getTestFlightCrashLog))
    }

    @Test func existingBuildListAcceptsVersionSort() throws {
        let parser = CLIParser()
        let options = ["--account-id", "account", "--app-id", "app"]
        let sortedOptions = options + ["--sort", "version"]
        #expect(try BuildsListCommand.parse(options).sort == .uploadedDate)
        #expect(try BuildsListCommand.parse(sortedOptions).sort == .version)
        #expect(try parser.parse(["builds", "list"] + sortedOptions).actionID == .listBuilds)
        #expect(throws: CLIUsageError.self) {
            try parser.parse(["builds", "list"] + options + ["--sort", "unrecognized"])
        }
    }
}
