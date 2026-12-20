import ArgumentParser

struct MCPCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mcp",
        abstract: "Work with the AppDab MCP server.",
        subcommands: [MCPServeCommand.self],
    )
}

struct MCPServeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serve",
        abstract: "Run the MCP server over standard input and output.",
    )
}
