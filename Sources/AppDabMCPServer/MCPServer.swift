import AppDabAutomation
import Foundation
import MCP

public final class MCPServer: Sendable {
    private let makeExecutor: @Sendable () -> Executor
    private let registry: AutomationRegistry
    private let version: String

    public init(
        makeExecutor: @escaping @Sendable () -> Executor,
        registry: AutomationRegistry = .standard,
        version: String,
    ) {
        self.makeExecutor = makeExecutor
        self.registry = registry
        self.version = version
    }

    public func makeServer() async -> Server {
        let server = Server(
            name: "AppDabMCP",
            version: version,
            instructions: "Work with App Store Connect through AppDab.",
            capabilities: .init(tools: .init(listChanged: false)),
        )

        let registry = registry
        let tools = registry.descriptors.map { descriptor in
            Self.tool(for: descriptor, directWrite: registry.supportsDirectWriteExecution(for: descriptor.id))
        }
        await server.setHandler(for: ListTools.self) { _, _ in
            ListTools.Result(tools: tools)
        }
        await server.setHandler(for: CallTool.self) { [makeExecutor] request, _ in
            await Self.callTool(
                request,
                makeExecutor: makeExecutor,
                registry: registry,
            )
        }
        return server
    }

    public func runStdio() async throws {
        let server = await makeServer()
        try await server.start(transport: StdioTransport())
        try await server.waitUntilFinished()
    }

    private static func tool(for descriptor: AutomationActionDescriptor, directWrite: Bool) -> Tool {
        let guardedWrite = descriptor.safety == .write && !directWrite
        return Tool(
            name: descriptor.id.rawValue,
            description: descriptor.description,
            inputSchema: inputSchema(for: descriptor, guardedWrite: guardedWrite),
            title: descriptor.title,
            annotations: annotations(for: descriptor.safety, directWrite: directWrite),
            outputSchema: responseEnvelopeSchema(
                dataSchema: descriptor.outputSchema,
                guardedWrite: guardedWrite,
            ),
        )
    }

    private static func inputSchema(for descriptor: AutomationActionDescriptor, guardedWrite: Bool) -> Value {
        guard guardedWrite,
              case var .object(schema) = mcpValue(descriptor.inputSchema),
              case var .object(properties) = schema["properties"]
        else {
            return mcpValue(descriptor.inputSchema)
        }
        properties["_execution"] = .object([
            "type": .string("object"),
            "properties": .object([
                "mode": .object([
                    "type": .string("string"),
                    "enum": .array([
                        .string("preview"),
                        .string("commit"),
                        .string("reconcile"),
                    ]),
                ]),
                "confirmationFingerprint": .object(["type": .string("string")]),
                "idempotencyKey": .object(["type": .string("string")]),
            ]),
            "additionalProperties": .bool(false),
        ])
        schema["properties"] = .object(properties)
        return .object(schema)
    }

    private static func annotations(for safety: AutomationExecutionSafety, directWrite: Bool) -> Tool.Annotations {
        switch safety {
        case .read:
            Tool.Annotations(
                readOnlyHint: true,
                destructiveHint: false,
                idempotentHint: true,
                openWorldHint: true,
            )
        case .draft:
            Tool.Annotations(
                readOnlyHint: false,
                destructiveHint: false,
                idempotentHint: true,
                openWorldHint: false,
            )
        case .write:
            Tool.Annotations(
                readOnlyHint: false,
                destructiveHint: true,
                idempotentHint: !directWrite,
                openWorldHint: true,
            )
        }
    }

    private static func responseEnvelopeSchema(
        dataSchema: AutomationValue,
        guardedWrite: Bool,
    ) -> Value {
        let responseSchema = envelopeSchema(dataSchema: mcpValue(dataSchema))
        guard guardedWrite else {
            return .object(["type": .string("object"), "oneOf": .array([responseSchema, errorEnvelopeSchema])])
        }

        let emptyDataSchema: Value = .object([
            "type": .string("object"),
            "maxProperties": .int(0),
        ])
        return .object([
            "type": .string("object"),
            "oneOf": .array([
                envelopeSchema(dataSchema: emptyDataSchema, plan: mutationPlanSchema),
                envelopeSchema(dataSchema: mcpValue(dataSchema), receipt: mutationReceiptSchema),
                envelopeSchema(dataSchema: emptyDataSchema),
                errorEnvelopeSchema,
            ]),
        ])
    }

    private static var errorEnvelopeSchema: Value {
        .object([
            "type": .string("object"),
            "properties": .object([
                "error": .object([
                    "type": .string("object"),
                    "properties": .object([
                        "code": .object(["type": .string("string")]),
                        "message": .object(["type": .string("string")]),
                    ]),
                    "required": .array([.string("code"), .string("message")]),
                    "additionalProperties": .bool(false),
                ]),
            ]),
            "required": .array([.string("error")]),
            "additionalProperties": .bool(false),
        ])
    }

    private static func envelopeSchema(
        dataSchema: Value,
        plan: Value? = nil,
        receipt: Value? = nil,
    ) -> Value {
        var properties: [String: Value] = [
            "action": .object(["type": .string("string")]),
            "summary": .object(["type": .string("string")]),
            "data": dataSchema,
        ]
        var required: [Value] = [.string("action"), .string("summary"), .string("data")]
        if let plan {
            properties["plan"] = plan
            required.append(.string("plan"))
        }
        if let receipt {
            properties["receipt"] = receipt
            required.append(.string("receipt"))
        }
        return .object([
            "type": .string("object"),
            "properties": .object(properties),
            "required": .array(required),
            "additionalProperties": .bool(false),
        ])
    }

    private static var mutationPlanSchema: Value {
        .object([
            "type": .string("object"),
            "properties": .object([
                "planID": .object(["type": .string("string")]),
                "actionID": .object(["type": .string("string")]),
                "targetIdentifiers": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                ]),
                "redactedSummary": .object(["type": .string("string")]),
                "canonicalInputHash": .object(["type": .string("string")]),
                "confirmationFingerprint": .object(["type": .string("string")]),
                "remotePreconditions": .object(["type": .string("object")]),
                "createdAt": .object(["type": .string("string")]),
                "expiresAt": .object(["type": .string("string")]),
            ]),
            "required": .array([
                .string("planID"), .string("actionID"), .string("targetIdentifiers"),
                .string("redactedSummary"), .string("canonicalInputHash"),
                .string("confirmationFingerprint"), .string("remotePreconditions"),
                .string("createdAt"), .string("expiresAt"),
            ]),
            "additionalProperties": .bool(false),
        ])
    }

    private static var mutationReceiptSchema: Value {
        .object([
            "type": .string("object"),
            "properties": .object([
                "actionID": .object(["type": .string("string")]),
                "confirmationFingerprint": .object(["type": .string("string")]),
                "idempotencyKey": .object(["type": .string("string")]),
                "canonicalInputHash": .object(["type": .string("string")]),
                "redactedSummary": .object(["type": .string("string")]),
                "redactedReplayData": .object(["type": .string("object")]),
                "committedAt": .object(["type": .string("string")]),
            ]),
            "required": .array([
                .string("actionID"), .string("confirmationFingerprint"),
                .string("idempotencyKey"), .string("canonicalInputHash"),
                .string("redactedSummary"), .string("redactedReplayData"),
                .string("committedAt"),
            ]),
            "additionalProperties": .bool(false),
        ])
    }

    private static func callTool(
        _ request: CallTool.Parameters,
        makeExecutor: @Sendable () -> Executor,
        registry: AutomationRegistry,
    ) async -> CallTool.Result {
        guard let descriptor = registry.descriptor(named: request.name) else {
            return errorResult(code: "tool_not_found", message: "Unknown tool \(request.name).")
        }

        do {
            var rawArguments = request.arguments ?? [:]
            let execution = rawArguments.removeValue(forKey: "_execution")
            if execution != nil, registry.supportsDirectWriteExecution(for: descriptor.id) {
                throw AutomationExecutionError.invalidExecutionContext(
                    "This tool executes directly and does not accept the reserved _execution argument.",
                )
            }
            let executionContext = try executionContext(from: execution)
            let arguments = automationArguments(from: rawArguments)
            let response = try await makeExecutor().execute(.init(
                actionID: descriptor.id,
                arguments: arguments,
                executionContext: executionContext,
            ))
            let envelope = response.envelope
            return try CallTool.Result(
                content: [.text(serializedEnvelope(envelope))],
                structuredContent: Optional.some(mcpValue(envelope)),
            )
        } catch {
            let presentedError = AutomationErrorPresentation.present(error)
            return errorResult(code: presentedError.code, message: presentedError.message)
        }
    }

    private static func executionContext(from value: Value?) throws -> AutomationExecutionContext {
        guard let value else {
            return .init()
        }
        guard case let .object(object) = value else {
            throw AutomationExecutionError.invalidExecutionContext(
                "The reserved _execution argument must be an object.",
            )
        }
        let allowedKeys = Set(["mode", "confirmationFingerprint", "idempotencyKey"])
        let unknownKeys = Set(object.keys).subtracting(allowedKeys)
        guard unknownKeys.isEmpty else {
            throw AutomationExecutionError.invalidExecutionContext(
                "Unknown _execution arguments: \(unknownKeys.sorted().joined(separator: ", ")).",
            )
        }

        let mode: AutomationExecutionMode
        if let value = object["mode"] {
            guard let rawMode = value.stringValue,
                  let parsedMode = AutomationExecutionMode(rawValue: rawMode),
                  parsedMode != .execute
            else {
                throw AutomationExecutionError.invalidExecutionContext(
                    "The _execution mode must be preview, commit, or reconcile.",
                )
            }
            mode = parsedMode
        } else {
            mode = .preview
        }

        let confirmationFingerprint = try optionalString(
            object["confirmationFingerprint"],
            named: "confirmationFingerprint",
        )
        let idempotencyKey = try optionalString(
            object["idempotencyKey"],
            named: "idempotencyKey",
        )
        let hasConfirmation = confirmationFingerprint != nil || idempotencyKey != nil

        guard (confirmationFingerprint == nil) == (idempotencyKey == nil) else {
            throw AutomationExecutionError.invalidExecutionContext(
                "The _execution confirmationFingerprint and idempotencyKey values are required together.",
            )
        }
        if mode == .preview, object["mode"] == nil, hasConfirmation {
            throw AutomationExecutionError.invalidExecutionContext(
                "The _execution mode must be commit or reconcile when confirmation values are provided.",
            )
        }
        if mode == .preview, hasConfirmation {
            throw AutomationExecutionError.invalidExecutionContext(
                "The _execution preview mode does not accept confirmation values.",
            )
        }
        if mode == .commit || mode == .reconcile, !hasConfirmation {
            throw AutomationExecutionError.invalidExecutionContext(
                "The _execution \(mode.rawValue) mode requires confirmationFingerprint and idempotencyKey.",
            )
        }

        return .init(
            mode: mode,
            confirmationFingerprint: confirmationFingerprint,
            idempotencyKey: idempotencyKey,
        )
    }

    private static func optionalString(_ value: Value?, named name: String) throws -> String? {
        guard let value else { return nil }
        guard let string = value.stringValue, !string.isEmpty else {
            throw AutomationExecutionError.invalidExecutionContext(
                "The _execution \(name) value must be a nonempty string.",
            )
        }
        return string
    }

    private static func errorResult(code: String, message: String) -> CallTool.Result {
        let envelope: AutomationValue = .object([
            "error": .object([
                "code": .string(code),
                "message": .string(message),
            ]),
        ])
        return CallTool.Result(
            content: [.text((try? serializedEnvelope(envelope)) ?? message)],
            structuredContent: Optional.some(mcpValue(envelope)),
            isError: true,
        )
    }

    private static func serializedEnvelope(_ envelope: AutomationValue) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try String(decoding: encoder.encode(envelope), as: UTF8.self)
    }

    private static func automationArguments(
        from arguments: [String: Value],
    ) -> [String: AutomationValue] {
        arguments.mapValues(automationValue(from:))
    }

    private static func automationValue(from value: Value) -> AutomationValue {
        switch value {
        case .null:
            .null
        case let .bool(value):
            .bool(value)
        case let .int(value):
            .integer(value)
        case let .double(value):
            .double(value)
        case let .string(value):
            .string(value)
        case let .array(values):
            .array(values.map(automationValue(from:)))
        case let .object(values):
            .object(values.mapValues(automationValue(from:)))
        }
    }

    private static func mcpValue(_ value: AutomationValue) -> Value {
        switch value {
        case let .object(values):
            .object(values.mapValues(mcpValue(_:)))
        case let .array(values):
            .array(values.map(mcpValue(_:)))
        case let .string(value):
            .string(value)
        case let .integer(value):
            .int(value)
        case let .double(value):
            .double(value)
        case let .bool(value):
            .bool(value)
        case .null:
            .null
        }
    }
}
