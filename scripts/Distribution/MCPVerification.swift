import Darwin
import Foundation

/// Verify the actual stdio executable without linking the MCP SDK into release tooling.
func verifyMCP(_ executable: URL, expectedVersion: String? = nil, expectedAccountIDs: Set<String>? = nil) throws {
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    process.executableURL = executable
    process.standardInput = input
    process.standardOutput = output
    // Diagnostics may contain account details; do not print arbitrary subprocess output.
    process.standardError = FileHandle.nullDevice
    let terminated = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in terminated.signal() }
    try process.run()
    let writer = input.fileHandleForWriting
    let reader = output.fileHandleForReading
    // Suppress SIGPIPE so a child exiting early produces a write error.
    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
    defer {
        try? writer.close()
        try? reader.close()
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
        }
    }

    func send(_ message: [String: Any]) throws {
        var data = try JSONSerialization.data(withJSONObject: message)
        data.append(0x0A)
        try writer.write(contentsOf: data)
    }

    var pending = Data()
    func readChunk(until deadline: DispatchTime) throws -> Data {
        while true {
            let now = DispatchTime.now()
            guard now < deadline else { break }
            let remaining = deadline.uptimeNanoseconds - now.uptimeNanoseconds
            let timeout = Int32(min(remaining / 1_000_000 + 1, UInt64(Int32.max)))
            var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, timeout)
            if ready == 0 {
                break
            }
            if ready < 0 {
                if errno == EINTR {
                    continue
                }
                throw Failure("Could not read MCP stdout.")
            }
            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = bytes.withUnsafeMutableBytes { read(reader.fileDescriptor, $0.baseAddress, $0.count) }
            if count < 0 {
                if errno == EINTR {
                    continue
                }
                throw Failure("Could not read MCP stdout.")
            }
            return Data(bytes.prefix(count))
        }
        throw Failure("Timed out waiting for MCP stdout.")
    }

    func reply(_ id: Int) throws -> [String: Any] {
        let deadline = DispatchTime.now() + .seconds(10)
        while !pending.contains(0x0A) {
            let chunk = try readChunk(until: deadline)
            guard !chunk.isEmpty, pending.count + chunk.count <= 16 * 1024 * 1024 else { throw Failure("Missing or oversized MCP response.") }
            pending.append(chunk)
        }
        guard let newline = pending.firstIndex(of: 0x0A),
              let message = try? JSONSerialization.jsonObject(with: Data(pending[..<newline])) as? [String: Any],
              message["jsonrpc"] as? String == "2.0", message["id"] as? Int == id,
              let result = message["result"] as? [String: Any]
        else { throw Failure("Unexpected MCP response for request \(id).") }
        pending.removeSubrange(...newline)
        return result
    }

    try send([
        "jsonrpc": "2.0", "id": 1, "method": "initialize",
        "params": [
            "protocolVersion": "2025-11-25",
            "capabilities": ["experimental": ["codex/auth-change": [String: Any]()]],
            "clientInfo": ["name": "dab-smoke-test", "version": "1.0"],
        ],
    ])
    let initialized = try reply(1)
    guard initialized["protocolVersion"] as? String == "2025-11-25",
          let server = initialized["serverInfo"] as? [String: Any], server["name"] as? String == "AppDabMCP",
          let version = server["version"] as? String, expectedVersion == nil || version == expectedVersion
    else { throw Failure("Unexpected MCP server identity, version, or protocol.") }

    try send(["jsonrpc": "2.0", "method": "notifications/initialized"])
    try send(["jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": [String: Any]()])
    guard let tools = try reply(2)["tools"] as? [[String: Any]] else { throw Failure("Missing MCP tool inventory.") }
    let names = Set(tools.compactMap { $0["name"] as? String })
    guard Set(["list_accounts", "list_apps", "upload_screenshot", "download_screenshot"]).isSubset(of: names) else { throw Failure("MCP tool inventory is incomplete.") }

    if let expectedAccountIDs {
        try send(["jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": ["name": "list_accounts", "arguments": [String: Any]()]])
        let response = try reply(3)
        guard response["isError"] as? Bool != true,
              let envelope = response["structuredContent"] as? [String: Any],
              try accountIDs(in: envelope) == expectedAccountIDs
        else { throw Failure("CLI and MCP see different accounts or MCP account lookup failed.") }
    }

    try writer.close()
    guard pending.isEmpty, try readChunk(until: .now() + .seconds(10)).isEmpty else { throw Failure("MCP produced unexpected stdout after the final response.") }
    guard terminated.wait(timeout: .now() + .seconds(10)) == .success else { throw Failure("MCP did not stop after stdin closed.") }
    guard process.terminationStatus == 0 else { throw Failure("MCP exited with status \(process.terminationStatus).") }
    print("MCP \(version): \(names.count) tools, clean stdout and shutdown.")
}
