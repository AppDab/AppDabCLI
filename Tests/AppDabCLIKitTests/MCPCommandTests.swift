import AppDabAutomation
@testable import AppDabCLIKit
import AppDabKitTestSupport
import Testing

struct MCPCommandTests {
    @Test func servesWithoutOrdinaryCLIOutput() async {
        let invocation = MCPInvocationCounter()
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()), serveMCP: {
            await invocation.increment()
        })
        let result = await runner.run(arguments: ["mcp", "serve"])
        #expect(result == CLIResult(exitCode: 0))
        #expect(await invocation.count == 1)
    }

    @Test func helpAndInvalidFlagsDoNotStartServer() async {
        let invocation = MCPInvocationCounter()
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()), serveMCP: {
            await invocation.increment()
        })
        for arguments in [["--help"], ["mcp"], ["mcp", "--help"], ["mcp", "serve", "--help"]] {
            let result = await runner.run(arguments: arguments)
            #expect(result.exitCode == 0)
            #expect(result.standardOutput.contains(arguments.count == 3 ? "standard input and output" : "mcp"))
        }
        let invalid = await runner.run(arguments: ["mcp", "serve", "--unknown"])
        #expect(invalid.exitCode == 2)
        #expect(invalid.standardOutput.isEmpty)
        #expect(await invocation.count == 0)
    }

    @Test func serverStartupFailureIsReportedOnlyOnStandardError() async {
        enum StartupFailure: Error { case unavailable }
        let runner = CLIRunner(executor: Executor(dataProvider: MockAutomationDataProvider()), serveMCP: {
            throw StartupFailure.unavailable
        })
        let result = await runner.run(arguments: ["mcp", "serve"])
        #expect(result.exitCode == 1)
        #expect(result.standardOutput.isEmpty)
        #expect(result.standardError.hasPrefix("MCP server failed:"))
    }
}

private actor MCPInvocationCounter {
    private(set) var count = 0

    func increment() {
        count += 1
    }
}
