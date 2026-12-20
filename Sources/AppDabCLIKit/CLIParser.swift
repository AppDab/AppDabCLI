import AppDabAutomation
import AppDabServices
import ArgumentParser
import Foundation

enum CLIParsedCommand {
    case action(CLIInvocation)
    case serveMCP
}

public struct CLIParser: Sendable {
    public init() {}

    public func parse(_ arguments: [String]) throws -> CLIInvocation {
        switch try parseCommand(arguments) {
        case let .action(invocation): invocation
        case .serveMCP: throw CLIUsageError("The MCP server is not an App Store Connect action.")
        }
    }

    func parseCommand(_ arguments: [String]) throws -> CLIParsedCommand {
        guard !arguments.isEmpty else {
            throw CLIHelpRequest(RootCommand.helpMessage())
        }
        if arguments.last == "--help" || arguments.last == "-h" {
            throw CLIHelpRequest(helpMessage(for: Array(arguments.dropLast())))
        }
        if arguments.first == "help" {
            throw CLIHelpRequest(helpMessage(for: Array(arguments.dropFirst())))
        }

        do {
            let parsedCommand = try RootCommand.parseAsRoot(arguments)
            if parsedCommand is MCPServeCommand {
                return .serveMCP
            }
            if parsedCommand is MCPCommand {
                throw CLIHelpRequest(RootCommand.helpMessage(for: MCPCommand.self))
            }
            guard let command = parsedCommand as? any InvokingCommand else {
                throw CLIHelpRequest(RootCommand.helpMessage())
            }
            return .action(command.invocation.withOriginalArguments(arguments))
        } catch let helpRequest as CLIHelpRequest {
            throw helpRequest
        } catch let cleanExit as CleanExit {
            throw CLIHelpRequest(RootCommand.fullMessage(for: cleanExit))
        } catch {
            throw CLIUsageError(RootCommand.fullMessage(for: error))
        }
    }

    private func helpMessage(for commandPath: [String]) -> String {
        switch commandPath {
        case ["mcp"]: RootCommand.helpMessage(for: MCPCommand.self)
        case ["mcp", "serve"]: RootCommand.helpMessage(for: MCPServeCommand.self)
        case ["screenshots"]: RootCommand.helpMessage(for: ScreenshotsCommand.self)
        case ["appPreviews"]: RootCommand.helpMessage(for: AppPreviewsCommand.self)
        case ["screenshots", "list"]: RootCommand.helpMessage(for: ScreenshotsListCommand.self)
        case ["screenshots", "get"]: RootCommand.helpMessage(for: ScreenshotsGetCommand.self)
        case ["screenshots", "upload"]: RootCommand.helpMessage(for: ScreenshotsUploadCommand.self)
        case ["screenshots", "download"]: RootCommand.helpMessage(for: ScreenshotsDownloadCommand.self)
        case ["screenshots", "remove"]: RootCommand.helpMessage(for: ScreenshotsRemoveCommand.self)
        case ["screenshots", "reorder"]: RootCommand.helpMessage(for: ScreenshotsReorderCommand.self)
        case ["appPreviews", "list"]: RootCommand.helpMessage(for: AppPreviewsListCommand.self)
        case ["appPreviews", "get"]: RootCommand.helpMessage(for: AppPreviewsGetCommand.self)
        case ["appPreviews", "upload"]: RootCommand.helpMessage(for: AppPreviewsUploadCommand.self)
        case ["appPreviews", "download"]: RootCommand.helpMessage(for: AppPreviewsDownloadCommand.self)
        case ["appPreviews", "remove"]: RootCommand.helpMessage(for: AppPreviewsRemoveCommand.self)
        case ["appPreviews", "reorder"]: RootCommand.helpMessage(for: AppPreviewsReorderCommand.self)
        case ["accounts"]:
            RootCommand.helpMessage(for: AccountsCommand.self)
        case ["accounts", "list"]:
            RootCommand.helpMessage(for: AccountsListCommand.self)
        case ["accounts", "add"]:
            RootCommand.helpMessage(for: AccountsAddCommand.self)
        case ["accounts", "remove"]:
            RootCommand.helpMessage(for: AccountsRemoveCommand.self)
        case ["accounts", "verify"]:
            RootCommand.helpMessage(for: AccountsVerifyCommand.self)
        case ["apps"]:
            RootCommand.helpMessage(for: AppsCommand.self)
        case ["apps", "list"]:
            RootCommand.helpMessage(for: AppsListCommand.self)
        case ["apps", "get"]:
            RootCommand.helpMessage(for: AppsGetCommand.self)
        case ["appVersion"]:
            RootCommand.helpMessage(for: AppVersionCommand.self)
        case ["appVersion", "list"]:
            RootCommand.helpMessage(for: AppVersionListCommand.self)
        case ["appVersion", "get"]:
            RootCommand.helpMessage(for: AppVersionGetCommand.self)
        case ["appVersion", "create"]:
            RootCommand.helpMessage(for: AppVersionCreateCommand.self)
        case ["builds"]:
            RootCommand.helpMessage(for: BuildsCommand.self)
        case ["builds", "list"]:
            RootCommand.helpMessage(for: BuildsListCommand.self)
        case ["builds", "get"]:
            RootCommand.helpMessage(for: BuildsGetCommand.self)
        case ["builds", "addTester"]:
            RootCommand.helpMessage(for: BuildsAddTesterCommand.self)
        case ["builds", "removeTester"]:
            RootCommand.helpMessage(for: BuildsRemoveTesterCommand.self)
        case ["builds", "addBetaGroup"]:
            RootCommand.helpMessage(for: BuildsAddBetaGroupCommand.self)
        case ["builds", "removeBetaGroup"]:
            RootCommand.helpMessage(for: BuildsRemoveBetaGroupCommand.self)
        case ["builds", "submitForBetaReview"]:
            RootCommand.helpMessage(for: BuildsSubmitForBetaReviewCommand.self)
        case ["builds", "expire"]:
            RootCommand.helpMessage(for: BuildsExpireCommand.self)
        case ["builds", "setExportCompliance"]:
            RootCommand.helpMessage(for: BuildsSetExportComplianceCommand.self)
        case ["testflight"]:
            RootCommand.helpMessage(for: TestFlightCommand.self)
        case ["testflight", "feedback"]:
            RootCommand.helpMessage(for: TestFlightFeedbackCommand.self)
        case ["testflight", "feedback", "list"]:
            RootCommand.helpMessage(for: TestFlightFeedbackListCommand.self)
        case ["testflight", "feedback", "get"]:
            RootCommand.helpMessage(for: TestFlightFeedbackGetCommand.self)
        case ["testflight", "crashes"]:
            RootCommand.helpMessage(for: TestFlightCrashesCommand.self)
        case ["testflight", "crashes", "list"]:
            RootCommand.helpMessage(for: TestFlightCrashesListCommand.self)
        case ["testflight", "crashes", "get"]:
            RootCommand.helpMessage(for: TestFlightCrashesGetCommand.self)
        case ["testflight", "crashes", "log"]:
            RootCommand.helpMessage(for: TestFlightCrashesLogCommand.self)
        case ["xcodeCloud"]:
            RootCommand.helpMessage(for: XcodeCloudCommand.self)
        case ["xcodeCloud", "listWorkflows"]:
            RootCommand.helpMessage(for: XcodeCloudListWorkflowsCommand.self)
        case ["xcodeCloud", "getWorkflow"]:
            RootCommand.helpMessage(for: XcodeCloudGetWorkflowCommand.self)
        case ["xcodeCloud", "listGitReferences"]:
            RootCommand.helpMessage(for: XcodeCloudListGitReferencesCommand.self)
        case ["xcodeCloud", "startBuild"]:
            RootCommand.helpMessage(for: XcodeCloudStartBuildCommand.self)
        case ["xcodeCloud", "getBuild"]:
            RootCommand.helpMessage(for: XcodeCloudGetBuildCommand.self)
        case ["betaGroups"]:
            RootCommand.helpMessage(for: BetaGroupsCommand.self)
        case ["betaGroups", "list"]:
            RootCommand.helpMessage(for: BetaGroupsListCommand.self)
        case ["betaGroups", "get"]:
            RootCommand.helpMessage(for: BetaGroupsGetCommand.self)
        case ["betaGroups", "create"]:
            RootCommand.helpMessage(for: BetaGroupsCreateCommand.self)
        case ["betaGroups", "update"]:
            RootCommand.helpMessage(for: BetaGroupsUpdateCommand.self)
        case ["betaGroups", "delete"]:
            RootCommand.helpMessage(for: BetaGroupsDeleteCommand.self)
        case ["betaGroups", "addBuild"]:
            RootCommand.helpMessage(for: BetaGroupsAddBuildCommand.self)
        case ["betaGroups", "removeBuild"]:
            RootCommand.helpMessage(for: BetaGroupsRemoveBuildCommand.self)
        case ["betaGroups", "addTester"]:
            RootCommand.helpMessage(for: BetaGroupsAddTesterCommand.self)
        case ["betaGroups", "removeTester"]:
            RootCommand.helpMessage(for: BetaGroupsRemoveTesterCommand.self)
        case ["betaTesters"]:
            RootCommand.helpMessage(for: BetaTestersCommand.self)
        case ["betaTesters", "list"]:
            RootCommand.helpMessage(for: BetaTestersListCommand.self)
        case ["betaTesters", "invite"]:
            RootCommand.helpMessage(for: BetaTestersInviteCommand.self)
        case ["betaTesters", "sendInvitation"]:
            RootCommand.helpMessage(for: BetaTestersSendInvitationCommand.self)
        case ["betaBuildLocalizations"]:
            RootCommand.helpMessage(for: BetaBuildLocalizationsCommand.self)
        case ["betaBuildLocalizations", "update"]:
            RootCommand.helpMessage(for: BetaBuildLocalizationsUpdateCommand.self)
        case ["betaAppTesting"]:
            RootCommand.helpMessage(for: BetaAppTestingCommand.self)
        case ["betaAppTesting", "listLocalizations"]:
            RootCommand.helpMessage(for: BetaAppTestingListLocalizationsCommand.self)
        case ["betaAppTesting", "createLocalization"]:
            RootCommand.helpMessage(for: BetaAppTestingCreateLocalizationCommand.self)
        case ["betaAppTesting", "updateLocalization"]:
            RootCommand.helpMessage(for: BetaAppTestingUpdateLocalizationCommand.self)
        case ["betaAppTesting", "deleteLocalization"]:
            RootCommand.helpMessage(for: BetaAppTestingDeleteLocalizationCommand.self)
        case ["betaAppTesting", "getReviewDetail"]:
            RootCommand.helpMessage(for: BetaAppTestingGetReviewDetailCommand.self)
        case ["betaAppTesting", "updateReviewDetail"]:
            RootCommand.helpMessage(for: BetaAppTestingUpdateReviewDetailCommand.self)
        case ["betaAppTesting", "getLicenseAgreement"]:
            RootCommand.helpMessage(for: BetaAppTestingGetLicenseAgreementCommand.self)
        case ["betaAppTesting", "updateLicenseAgreement"]:
            RootCommand.helpMessage(for: BetaAppTestingUpdateLicenseAgreementCommand.self)
        case ["reviews"]:
            RootCommand.helpMessage(for: ReviewsCommand.self)
        case ["reviews", "list"]:
            RootCommand.helpMessage(for: ReviewsListCommand.self)
        case ["reviews", "get"]:
            RootCommand.helpMessage(for: ReviewsGetCommand.self)
        default:
            RootCommand.helpMessage()
        }
    }
}

extension CLIOutputFormat: ExpressibleByArgument {
    public static var allValueStrings: [String] {
        allCases.map(\.rawValue)
    }
}
