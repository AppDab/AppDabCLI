import Foundation

enum MCPError: LocalizedError {
    case unsupportedBinaryArgument

    var errorDescription: String? {
        "Binary tool arguments are not supported."
    }
}
