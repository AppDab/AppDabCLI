import AppDabAutomation
import ArgumentParser
import Foundation

struct TestFlightCrashesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "crashes",
        abstract: "Read TestFlight crash reports and logs.",
        subcommands: [TestFlightCrashesListCommand.self, TestFlightCrashesGetCommand.self, TestFlightCrashesLogCommand.self],
        defaultSubcommand: TestFlightCrashesListCommand.self,
    )
}

struct TestFlightCrashesListCommand: ParsableCommand, InvokingCommand {
    static let configuration = CommandConfiguration(commandName: "list", abstract: "List an app's crash reports.")

    @OptionGroup var scope: TestFlightScope
    @OptionGroup var pagination: TestFlightPagination
    @OptionGroup var output: OutputOptions

    var invocation: CLIInvocation {
        .read(
            ListTestFlightCrashFeedbackAction.self,
            input: .init(accountID: scope.accountID, appID: scope.appID, pagination: pagination.request),
            format: output.format,
            verbose: output.verbose,
            render: { result, style in
                guard !result.submissions.isEmpty else { return "No crash feedback found." }
                return TextTable(
                    headers: ["Submitted", "Build", "Device", "Submission ID"],
                    rows: result.submissions.map {
                        [$0.createdDate?.formatted(.iso8601) ?? "-", $0.buildNumber ?? "-", $0.deviceModel ?? "-", $0.id]
                    },
                ).render(style: style)
            },
            pagination: { $0.pagination },
        )
    }
}

struct TestFlightCrashSubmission: ParsableArguments {
    @OptionGroup var scope: TestFlightScope
    @Option(name: .customLong("submission-id"), help: "The App Store Connect crash submission identifier.")
    var submissionID: String

    var input: GetTestFlightCrashFeedbackInput {
        .init(accountID: scope.accountID, appID: scope.appID, submissionID: submissionID)
    }
}

struct TestFlightCrashesGetCommand: ParsableCommand, InvokingCommand {
    static let configuration = CommandConfiguration(commandName: "get", abstract: "Read a crash report.")

    @OptionGroup var submission: TestFlightCrashSubmission
    @OptionGroup var output: OutputOptions

    var invocation: CLIInvocation {
        .read(
            GetTestFlightCrashFeedbackAction.self,
            input: submission.input,
            format: output.format,
            verbose: output.verbose,
            render: { report, style in
                var lines = [
                    "Submitted: \(report.createdDate?.formatted(.iso8601) ?? "-")",
                    "Version: \(report.version ?? "-")", "Build: \(report.buildNumber ?? "-")",
                    "Device: \(report.deviceModel ?? "-")", "OS version: \(report.osVersion ?? "-")",
                ]
                if let comment = report.comment, !comment.isEmpty {
                    lines.append(comment)
                }
                return ([style.heading(style.sanitize(report.id))] + lines.map(style.sanitize)).joined(separator: "\n")
            },
        )
    }
}

struct TestFlightCrashesLogCommand: ParsableCommand, InvokingCommand {
    static let configuration = CommandConfiguration(commandName: "log", abstract: "Read the log for a crash report.")

    @OptionGroup var submission: TestFlightCrashSubmission
    @OptionGroup var output: OutputOptions

    var invocation: CLIInvocation {
        .read(
            GetTestFlightCrashLogAction.self,
            input: submission.input,
            format: output.format,
            verbose: output.verbose,
            render: { result, style in
                guard let text = result.logText, !text.isEmpty else { return "No crash log available." }
                return style.sanitize(text)
            },
        )
    }
}
