import AppDabAutomation
import AppDabCLIKit
import AppDabKitTestSupport
import Foundation
import Testing

struct CLIIntegrationTests {
    @Test func cliDoesNotExposeTheMCPServer() async {
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()))
        let help = await runner.run(arguments: ["--help"])
        #expect(help.exitCode == 0)
        #expect(!help.standardOutput.contains("mcp"))
        let result = await runner.run(arguments: ["mcp", "serve"])
        #expect(result.exitCode != 0)
    }

    @Test func resolvedCLIExecutesAgainstTheAppsKit() async throws {
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()))
        let result = await runner.run(arguments: ["accounts", "list", "--format", "json"])
        #expect(result.exitCode == 0)
        #expect(result.standardError.isEmpty)
        let envelope = try #require(JSONSerialization.jsonObject(with: Data(result.standardOutput.utf8)) as? [String: Any])
        #expect(envelope["action"] as? String == "list_accounts")
        let data = try #require(envelope["data"] as? [String: Any])
        let accounts = try #require(data["accounts"] as? [[String: Any]])
        #expect(accounts.first?["accountID"] as? String == "account-1")
    }

    @Test func resolvedCLIExposesAppVersionBuildAndReviewReads() async throws {
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()))
        let commands: [([String], String)] = [
            (["appVersion", "list", "--account-id", "account-1", "--app-id", "app-1"], "list_app_versions"),
            (["appVersion", "get", "--account-id", "account-1", "--app-id", "app-1", "--version-id", "version-1"], "get_app_version"),
            (["builds", "list", "--account-id", "account-1", "--app-id", "app-1"], "list_builds"),
            (["builds", "get", "--account-id", "account-1", "--build-id", "build-1"], "get_build"),
            (["reviews", "get", "--account-id", "account-1", "--review-id", "review-1"], "get_customer_review"),
        ]

        for (arguments, actionID) in commands {
            let result = await runner.run(arguments: arguments + ["--format", "json"])
            #expect(result.exitCode == 0)
            #expect(result.standardError.isEmpty)
            let envelope = try #require(JSONSerialization.jsonObject(with: Data(result.standardOutput.utf8)) as? [String: Any])
            #expect(envelope["action"] as? String == actionID)
        }
    }

    @Test func resolvedCLIExposesTestFlightWriteCommands() throws {
        let build = ["--account-id", "account-1", "--build-id", "build-1"]
        let group = ["--account-id", "account-1", "--beta-group-id", "group-1"]
        let commands: [([String], AutomationActionID)] = [
            (["builds", "addTester"] + build + ["--tester-id", "tester-1"], .addIndividualTesterToBuild),
            (["builds", "removeTester"] + build + ["--tester-id", "tester-1"], .removeIndividualTesterFromBuild),
            (["builds", "addBetaGroup"] + build + ["--beta-group-id", "group-1"], .addBetaGroupToBuild),
            (["builds", "removeBetaGroup"] + build + ["--beta-group-id", "group-1"], .removeBetaGroupFromBuild),
            (["builds", "submitForBetaReview"] + build + ["--no-auto-notify"], .submitBuildForBetaReview),
            (["builds", "expire"] + build, .expireBuild),
            (["betaGroups", "addTester"] + group + ["--tester-id", "tester-1"], .addTesterToBetaGroup),
            (["betaGroups", "removeTester"] + group + ["--tester-id", "tester-1"], .removeTesterFromBetaGroup),
        ]

        for (arguments, actionID) in commands {
            #expect(try CLIParser().parse(arguments).actionID == actionID)
        }
    }

    @Test func resolvedCLIExposesBetaGroupCommands() throws {
        let app = ["--account-id", "account-1", "--app-id", "app-1"]
        let group = ["--account-id", "account-1", "--beta-group-id", "group-1"]
        let commands: [([String], AutomationActionID)] = [
            (["betaGroups", "list"] + app, .listBetaGroups),
            (["betaGroups", "get"] + group, .getBetaGroup),
            (["betaGroups", "create"] + app + ["--name", "Early Access"], .createBetaGroup),
            (["betaGroups", "update"] + group + ["--feedback-enabled", "false"], .updateBetaGroup),
            (["betaGroups", "addBuild"] + group + ["--build-id", "build-1"], .addBuildToBetaGroup),
            (["betaGroups", "removeBuild"] + group + ["--build-id", "build-1"], .removeBuildFromBetaGroup),
        ]

        for (arguments, actionID) in commands {
            #expect(try CLIParser().parse(arguments).actionID == actionID)
        }
    }
}
