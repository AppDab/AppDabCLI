import AppDabMCPServer
import AppDabStandalone
import Foundation

@main
struct AppDabMCP {
    static func main() async {
        guard CommandLine.arguments.count == 1 else {
            FileHandle.standardError.write(Data("Usage: dab-mcp\n".utf8))
            Foundation.exit(2)
        }
        do {
            try await MCPServer(
                makeExecutor: StandaloneAutomationExecutor.makeFactory(),
                version: StandaloneApplicationBundle.version,
            ).runStdio()
        } catch {
            FileHandle.standardError.write(Data("MCP server failed: \(error.localizedDescription)\n".utf8))
            Foundation.exit(1)
        }
    }
}
