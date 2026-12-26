@testable import AppDabAutomation
import AppDabCLIKit
import AppDabKitTestSupport
@testable import AppDabMCPServer
import AppDabServices
import Foundation
import MCP
import Synchronization
import Testing

@Suite("MCP server contract")
struct AppDabMCPServerTests {
    @Test func negotiatesOfficialProtocolAndDiscoversRegistryTools() async throws {
        let connection = try await makeConnection()

        #expect(connection.initializeResult.protocolVersion == "2025-11-25")
        #expect(connection.initializeResult.serverInfo?.name == "AppDabMCP")
        #expect(connection.initializeResult.serverInfo?.version == "test-version")

        let list = try await connection.client.listTools()
        let tools = list.tools
        let nextCursor = list.nextCursor
        let expectedNames = AutomationRegistry.standard.descriptors.map(\.id.rawValue)

        #expect(tools.map(\.name) == expectedNames)
        #expect(nextCursor == nil)
        for descriptor in AutomationRegistry.standard.descriptors {
            #expect(tools.first(where: { $0.name == descriptor.id.rawValue })?.annotations.readOnlyHint == (descriptor.safety == .read))
        }
        #expect(tools.first(where: { $0.name == "create_app_version" })?.annotations.readOnlyHint == false)
        for tool in tools {
            let schema = try #require(tool.outputSchema?.objectValue)
            #expect(schema["type"] == .string("object"))
            let alternatives = try #require(schema["oneOf"]?.arrayValue)
            #expect(alternatives.contains { $0.objectValue?["properties"]?.objectValue?["data"] != nil })
            let errorEnvelope = try #require(alternatives.first { $0.objectValue?["properties"]?.objectValue?["error"] != nil }?.objectValue)
            #expect(errorEnvelope["type"] == .string("object"))
            #expect(errorEnvelope["required"] == .array([.string("error")]))
            #expect(errorEnvelope["additionalProperties"] == .bool(false))
            let error = try #require(errorEnvelope["properties"]?.objectValue?["error"]?.objectValue)
            #expect(error["type"] == .string("object"))
            #expect(error["required"] == .array([.string("code"), .string("message")]))
            #expect(error["properties"]?.objectValue?["code"]?.objectValue?["type"] == .string("string"))
            #expect(error["properties"]?.objectValue?["message"]?.objectValue?["type"] == .string("string"))
            #expect(error["additionalProperties"] == .bool(false))
        }
        let reviews = try #require(tools.first { $0.name == "list_customer_reviews" })
        let reviewData = try #require(reviews.outputSchema?.objectValue?["oneOf"]?.arrayValue?.first?
            .objectValue?["properties"]?.objectValue?["data"]?.objectValue)
        let reviewItem = reviewData["properties"]?.objectValue?["reviews"]?.objectValue?["items"]?.objectValue
        let response = reviewItem?["properties"]?.objectValue?["response"]?.objectValue
        #expect(reviewItem?["properties"]?.objectValue?["reviewID"]?.objectValue?["type"] == .string("string"))
        #expect(response?["properties"]?.objectValue?["responseBody"]?.objectValue?["type"] == .string("string"))
        let versions = try #require(tools.first { $0.name == "list_app_versions" })
        let versionData = versions.outputSchema?.objectValue?["oneOf"]?.arrayValue?.first?
            .objectValue?["properties"]?.objectValue?["data"]?.objectValue
        let versionItem = versionData?["properties"]?.objectValue?["versions"]?.objectValue?["items"]?.objectValue
        #expect(versionData?["required"]?.arrayValue?.contains(.string("appID")) == true)
        #expect(versionItem?["properties"]?.objectValue?["versionID"]?.objectValue?["type"] == .string("string"))
        let builds = try #require(tools.first { $0.name == "list_builds" })
        let buildArguments = builds.inputSchema.objectValue?["properties"]?.objectValue
        #expect(buildArguments?["accountID"] != nil)
        #expect(buildArguments?["appID"] != nil)
        #expect(buildArguments?["sort"]?.objectValue?["default"] == .string("uploadedDate"))
        #expect(buildArguments?["account_id"] == nil)
        let buildData = builds.outputSchema?.objectValue?["oneOf"]?.arrayValue?.first?
            .objectValue?["properties"]?.objectValue?["data"]?.objectValue
        let buildItem = buildData?["properties"]?.objectValue?["builds"]?.objectValue?["items"]?.objectValue
        #expect(buildData?["required"]?.arrayValue?.contains(.string("pagination")) == true)
        #expect(buildItem?["properties"]?.objectValue?["buildID"]?.objectValue?["type"] == .string("string"))
        let build = try #require(tools.first { $0.name == "get_build" })
        let getBuildArguments = build.inputSchema.objectValue?["properties"]?.objectValue
        let getBuildData = build.outputSchema?.objectValue?["oneOf"]?.arrayValue?.first?
            .objectValue?["properties"]?.objectValue?["data"]?.objectValue
        #expect(getBuildArguments?["accountID"] != nil)
        #expect(getBuildArguments?["buildID"] != nil)
        #expect(getBuildData?["properties"]?.objectValue?["build"]?.objectValue?["type"] == .string("object"))

        let buildSchema = getBuildData?["properties"]?.objectValue?["build"]?.objectValue
        let buildProperties = buildSchema?["properties"]?.objectValue
        for field in ["internalBetaState", "externalBetaState"] {
            #expect(buildItem?["properties"]?.objectValue?[field]?.objectValue?["type"] == .string("string"))
            #expect(buildProperties?[field]?.objectValue?["type"] == .string("string"))
        }
        let testFlightSchema = buildProperties?["testFlight"]?.objectValue
        let testFlightDetail = testFlightSchema?["properties"]?.objectValue
        #expect(testFlightDetail?["appID"]?.objectValue?["type"] == .string("string"))
        #expect(testFlightDetail?["localizations"]?.objectValue?["type"] == .string("array"))
        #expect(testFlightDetail?["bundles"]?.objectValue?["type"] == .string("array"))

        let testFlightReads: [(String, [String])] = [
            ("list_builds", ["appID"]), ("get_build", ["buildID"]),
            ("list_testflight_screenshot_feedback", ["appID"]), ("get_testflight_screenshot_feedback", ["submissionID"]),
            ("list_testflight_crash_feedback", ["appID"]),
            ("get_testflight_crash_feedback", ["appID", "submissionID"]),
            ("get_testflight_crash_log", ["appID", "submissionID"]),
        ]
        for (name, scopeKeys) in testFlightReads {
            let tool = try #require(tools.first { $0.name == name })
            let required = try #require(tool.inputSchema.objectValue?["required"]?.arrayValue)
            #expect(tool.annotations.readOnlyHint == true)
            #expect(required == (["accountID"] + scopeKeys).map(Value.string))
        }

        let betaGroupReads: [AutomationActionID] = [.listBetaGroups, .getBetaGroup]
        for actionID in betaGroupReads {
            let tool = try #require(tools.first { $0.name == actionID.rawValue })
            #expect(tool.annotations.readOnlyHint == true)
            #expect(tool.inputSchema.objectValue?["properties"]?.objectValue?["accountID"] != nil)
            #expect(tool.inputSchema.objectValue?["properties"]?.objectValue?["_execution"] == nil)
        }
        let groupList = try #require(tools.first { $0.name == AutomationActionID.listBetaGroups.rawValue })
        let groupListData = groupList.outputSchema?.objectValue?["oneOf"]?.arrayValue?.first?
            .objectValue?["properties"]?.objectValue?["data"]?.objectValue
        #expect(groupListData?["properties"]?.objectValue?["betaGroups"]?.objectValue?["type"] == .string("array"))

        let testFlightWrites: [AutomationActionID] = [
            .addIndividualTesterToBuild, .removeIndividualTesterFromBuild,
            .addBetaGroupToBuild, .removeBetaGroupFromBuild,
            .submitBuildForBetaReview, .expireBuild,
            .addTesterToBetaGroup, .removeTesterFromBetaGroup,
            .createBetaGroup, .updateBetaGroup,
            .addBuildToBetaGroup, .removeBuildFromBetaGroup,
        ]
        for actionID in testFlightWrites {
            let tool = try #require(tools.first { $0.name == actionID.rawValue })
            #expect(tool.annotations.readOnlyHint == false)
            #expect(tool.inputSchema.objectValue?["properties"]?.objectValue?["accountID"] != nil)
            #expect(tool.inputSchema.objectValue?["properties"]?.objectValue?["_execution"] != nil)
        }

        await connection.close()
    }

    @Test func supportsStatelessProtocolDiscoveryAndCalls() async throws {
        let connection = try await makeConnection(protocolMode: .stateless(version: "2026-07-28"))
        do {
            #expect(connection.initializeResult.isStateless)
            #expect(connection.initializeResult.protocolVersion == "2026-07-28")
            #expect(connection.initializeResult.serverInfo?.name == "AppDabMCP")
            let tools = try await connection.client.listTools().tools
            #expect(tools.map(\.name) == AutomationRegistry.standard.descriptors.map(\.id.rawValue))
            let result = try await connection.callTool(name: "list_accounts")
            #expect(!result.isError)
            let accounts = result.structuredContent?.objectValue?["data"]?.objectValue?["accounts"]?.arrayValue
            #expect(accounts?.first?.objectValue?["accountID"] == .string("account-1"))
        } catch {
            await connection.close()
            throw error
        }
        await connection.close()
    }

    @Test func acceptsCodexObjectValuedExperimentalCapabilities() async throws {
        // Codex advertises this capability during session startup, while inventory
        // discovery may omit it. Both connections must be able to initialize.
        let capabilitiesJSON = #"""
        {
          "experimental": { "codex/auth-change": {} },
          "elicitation": { "form": {}, "url": {} }
        }
        """#
        let capabilities = try JSONDecoder().decode(
            Client.Capabilities.self,
            from: Data(capabilitiesJSON.utf8),
        )
        let connection = try await makeConnection(clientCapabilities: capabilities)
        do {
            #expect(connection.initializeResult.serverInfo?.name == "AppDabMCP")
            let tools = try await connection.client.listTools().tools
            #expect(tools.contains { $0.name == "list_accounts" })
            let result = try await connection.callTool(name: "list_accounts")
            #expect(result.isError != true)
            let accounts = result.structuredContent?.objectValue?["data"]?.objectValue?["accounts"]?.arrayValue
            #expect(accounts?.first?.objectValue?["accountID"] == .string("account-1"))
        } catch {
            await connection.close()
            throw error
        }
        await connection.close()
    }

    @Test func returnsSharedResponseEnvelopeForListAccounts() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(name: "list_accounts")
        let envelope = result.structuredContent?.objectValue
        let accounts = envelope?["data"]?.objectValue?["accounts"]?.arrayValue

        #expect(result.isError == false)
        #expect(envelope?["action"] == .string("list_accounts"))
        #expect(envelope?["summary"] == .string("Found 1 accounts."))
        #expect(accounts?.first?.objectValue?["accountID"] == .string("account-1"))
        #expect(try textEnvelope(result) == result.structuredContent)

        await connection.close()
    }

    @Test func verifiesAnAccountThroughTheMCPContract() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(
            name: "verify_account",
            arguments: ["accountID": .string("account-1")],
        )
        let account = result.structuredContent?.objectValue?["data"]?.objectValue?["account"]?.objectValue

        #expect(result.isError == false)
        #expect(account?["accountID"] == .string("account-1"))

        await connection.close()
    }

    @Test func createsFreshExecutorForEachToolCall() async throws {
        let calls = Mutex(0)
        let connection = try await makeConnection(makeExecutor: {
            let returnsEmptyCollections = calls.withLock { count in
                count += 1
                return count == 1
            }
            return Executor(dataProvider: MockAutomationDataProvider(returnsEmptyCollections: returnsEmptyCollections))
        })
        _ = try await connection.client.listTools()
        #expect(calls.withLock { $0 } == 0)
        let first = try await connection.callTool(name: "list_accounts")
        let second = try await connection.callTool(name: "list_accounts")
        #expect(first.structuredContent?.objectValue?["data"]?.objectValue?["accounts"]?.arrayValue?.isEmpty == true)
        #expect(second.structuredContent?.objectValue?["data"]?.objectValue?["accounts"]?.arrayValue?.count == 1)
        #expect(calls.withLock { $0 } == 2)
        await connection.close()
    }

    @Test func preservesStableDomainErrorsAcrossSDKTransport() async throws {
        let connection = try await makeConnection(
            dataProvider: MockAutomationDataProvider(appError: .accountNotFound("missing")),
        )

        let result = try await connection.callTool(
            name: "list_apps",
            arguments: ["accountID": .string("missing")],
        )
        let error = result.structuredContent?.objectValue?["error"]?.objectValue

        #expect(result.isError == true)
        #expect(error?["code"] == .string("account_not_found"))
        #expect(try textEnvelope(result) == result.structuredContent)

        await connection.close()
    }

    @Test func convertsNestedReviewResultsWithoutAdapterSpecificModels() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(
            name: "list_customer_reviews",
            arguments: [
                "accountID": .string("account-1"),
                "appID": .string("app-1"),
                "limit": .int(10),
            ],
        )
        let reviewID = result.structuredContent?.objectValue?["data"]?.objectValue?["reviews"]?
            .arrayValue?.first?.objectValue?["reviewID"]

        #expect(reviewID == .string("review-1"))

        await connection.close()
    }

    @Test func listsBuildsThroughTheSharedReadTool() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(
            name: "list_builds",
            arguments: [
                "accountID": .string("account-1"),
                "appID": .string("app-1"),
                "limit": .int(25),
            ],
        )
        let data = result.structuredContent?.objectValue?["data"]?.objectValue

        #expect(result.isError == false)
        #expect(data?["appID"] == .string("app-1"))
        #expect(data?["builds"]?.arrayValue?.first?.objectValue?["buildID"] == .string("build-1"))
        #expect(try textEnvelope(result) == result.structuredContent)

        await connection.close()
    }

    @Test func getsOneBuildThroughTheSharedReadTool() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(
            name: "get_build",
            arguments: [
                "accountID": .string("account-1"),
                "buildID": .string("build-1"),
            ],
        )
        let build = result.structuredContent?.objectValue?["data"]?.objectValue?["build"]?.objectValue

        #expect(result.isError == false)
        #expect(build?["buildID"] == .string("build-1"))
        #expect(try textEnvelope(result) == result.structuredContent)

        await connection.close()
    }

    @Test func discoversAndCallsXcodeCloudReadTools() async throws {
        let connection = try await makeConnection(dataProvider: XcodeCloudDataProvider())
        let tools = try await connection.client.listTools().tools
        let reads: [(AutomationActionID, String, String, String)] = [
            (.listXcodeCloudWorkflows, "appID", "app-1", "workflows"),
            (.getXcodeCloudWorkflow, "workflowID", "workflow-1", "workflow"),
            (.listXcodeCloudGitReferences, "repositoryID", "repository-1", "gitReferences"),
            (.getXcodeCloudBuild, "buildRunID", "run-1", "buildRun"),
        ]
        for (actionID, inputKey, inputValue, outputKey) in reads {
            let tool = try #require(tools.first { $0.name == actionID.rawValue })
            #expect(tool.annotations.readOnlyHint == true)
            let result = try await connection.callTool(
                name: tool.name,
                arguments: ["accountID": .string("account-1"), inputKey: .string(inputValue)],
            )
            #expect(result.isError == false)
            #expect(result.structuredContent?.objectValue?["data"]?.objectValue?[outputKey] != nil)
            #expect(try textEnvelope(result) == result.structuredContent)
        }

        await connection.close()
    }

    @Test func startsXcodeCloudBuildThroughTheDirectWriteTool() async throws {
        let provider = XcodeCloudDataProvider()
        let connection = try await makeConnection(dataProvider: provider)
        let tools = try await connection.client.listTools().tools
        let tool = try #require(tools.first { $0.name == "start_xcode_cloud_build" })

        #expect(tool.annotations.readOnlyHint == false)
        #expect(tool.annotations.idempotentHint == false)
        let inputProperties = tool.inputSchema.objectValue?["properties"]?.objectValue
        #expect(inputProperties?["_execution"] == nil)
        #expect(inputProperties?["clean"]?.objectValue?["type"] == .string("boolean"))
        let schemas = try #require(tool.outputSchema?.objectValue?["oneOf"]?.arrayValue)
        #expect(schemas.count == 2)
        let properties = schemas.first?.objectValue?["properties"]?.objectValue
        #expect(properties?["data"]?.objectValue?["properties"]?.objectValue?["buildRun"] != nil)
        #expect(properties?["plan"] == nil)
        #expect(properties?["receipt"] == nil)

        let arguments: [String: Value] = [
            "accountID": .string("account-1"),
            "workflowID": .string("workflow-1"),
            "sourceBranchOrTagID": .string("reference-1"),
            "clean": .bool(false),
        ]
        var previewArguments = arguments
        previewArguments["_execution"] = .object(["mode": .string("preview")])
        let preview = try await connection.callTool(name: tool.name, arguments: previewArguments)
        #expect(preview.isError == true)
        #expect(preview.structuredContent?.objectValue?["error"]?.objectValue?["code"] == .string("invalid_arguments"))
        #expect(await provider.startRequests.isEmpty)

        let result = try await connection.callTool(name: tool.name, arguments: arguments)
        #expect(result.isError == false)
        let envelope = result.structuredContent?.objectValue
        #expect(envelope?["data"]?.objectValue?["buildRun"]?.objectValue?["buildRunID"] == .string("run-1"))
        #expect(envelope?["plan"] == nil)
        #expect(envelope?["receipt"] == nil)
        #expect(try textEnvelope(result) == result.structuredContent)
        #expect(await provider.startRequests == [
            .init(workflowID: "workflow-1", sourceBranchOrTagID: "reference-1", clean: false),
        ])

        await connection.close()
    }

    @Test func rejectsUnknownToolsThroughCallToolContract() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(name: "not_an_appdab_tool")
        let code = result.structuredContent?.objectValue?["error"]?.objectValue?["code"]

        #expect(result.isError == true)
        #expect(code == .string("tool_not_found"))

        await connection.close()
    }

    @Test func writeToolsUseReservedExecutionPreviewAndCommitContract() async throws {
        let registry = try AutomationRegistry(actions: [
            .guarded(MCPFixtureWriteAction.self),
        ])
        let connection = try await makeConnection(registry: registry)

        let tools = try await connection.client.listTools().tools
        let executionSchema = tools.first?.inputSchema.objectValue?["properties"]?
            .objectValue?["_execution"]
        let previewDataSchema = tools.first?.outputSchema?.objectValue?["oneOf"]?.arrayValue?
            .first { alternative in
                alternative.objectValue?["required"]?.arrayValue?.contains(.string("plan")) == true
            }?.objectValue?["properties"]?.objectValue?["data"]
        #expect(executionSchema != nil)
        #expect(previewDataSchema == .object([
            "type": .string("object"),
            "maxProperties": .int(0),
        ]))

        let arguments: [String: Value] = [
            "targetID": .string("fixture-1"),
            "value": .string("new"),
        ]
        let preview = try await connection.callTool(
            name: mcpFixtureWriteID.rawValue,
            arguments: arguments.merging([
                "_execution": .object(["mode": .string("preview")]),
            ]) { _, new in new },
        )
        let fingerprint = try #require(
            preview.structuredContent?.objectValue?["plan"]?.objectValue?["confirmationFingerprint"]?
                .stringValue,
        )
        let commit = try await connection.callTool(
            name: mcpFixtureWriteID.rawValue,
            arguments: arguments.merging([
                "_execution": .object([
                    "mode": .string("commit"),
                    "confirmationFingerprint": .string(fingerprint),
                    "idempotencyKey": .string("mcp-fixture-key"),
                ]),
            ]) { _, new in new },
        )

        #expect(preview.isError == false)
        #expect(commit.isError == false)
        #expect(commit.structuredContent?.objectValue?["receipt"] != nil)
        #expect(try textEnvelope(preview) == preview.structuredContent)
        #expect(try textEnvelope(commit) == commit.structuredContent)

        let outputAlternatives = try #require(tools.first?.outputSchema?.objectValue?["oneOf"]?.arrayValue)
        #expect(outputAlternatives.count == 4)
        let planSchema = try #require(outputAlternatives.first { alternative in
            alternative.objectValue?["required"]?.arrayValue?.contains(.string("plan")) == true
        }?.objectValue?["properties"]?.objectValue?["plan"]?.objectValue)
        let receiptSchema = try #require(outputAlternatives.first { alternative in
            alternative.objectValue?["required"]?.arrayValue?.contains(.string("receipt")) == true
        }?.objectValue?["properties"]?.objectValue?["receipt"]?.objectValue)
        #expect(planSchema["additionalProperties"] == .bool(false))
        #expect(planSchema["required"]?.arrayValue?.contains(.string("confirmationFingerprint")) == true)
        #expect(receiptSchema["additionalProperties"] == .bool(false))
        #expect(receiptSchema["required"]?.arrayValue?.contains(.string("idempotencyKey")) == true)

        await connection.close()
    }

    @Test func createVersionToolUsesTheGuardedPreviewContract() async throws {
        let connection = try await makeConnection()

        let result = try await connection.callTool(
            name: "create_app_version",
            arguments: [
                "accountID": .string("account-1"),
                "appID": .string("app-1"),
                "platform": .string("IOS"),
                "version": .string("2.0"),
            ],
        )

        let plan = result.structuredContent?.objectValue?["plan"]?.objectValue
        #expect(result.isError == false)
        #expect(plan?["actionID"] == .string("create_app_version"))
        #expect(plan?["redactedSummary"] == .string("Create version 2.0 for iOS on AppDab."))

        await connection.close()
    }

    @Test func writeToolsRejectAmbiguousOrIncompleteExecutionContext() async throws {
        let registry = try AutomationRegistry(actions: [
            .guarded(MCPFixtureWriteAction.self),
        ])
        let connection = try await makeConnection(registry: registry)
        let arguments: [String: Value] = [
            "targetID": .string("fixture-1"),
            "value": .string("new"),
        ]

        let missingMode = try await connection.callTool(
            name: mcpFixtureWriteID.rawValue,
            arguments: arguments.merging([
                "_execution": .object([
                    "confirmationFingerprint": .string("fingerprint"),
                    "idempotencyKey": .string("key"),
                ]),
            ]) { _, new in new },
        )
        let previewWithConfirmation = try await connection.callTool(
            name: mcpFixtureWriteID.rawValue,
            arguments: arguments.merging([
                "_execution": .object([
                    "mode": .string("preview"),
                    "confirmationFingerprint": .string("fingerprint"),
                    "idempotencyKey": .string("key"),
                ]),
            ]) { _, new in new },
        )
        let commitWithoutConfirmation = try await connection.callTool(
            name: mcpFixtureWriteID.rawValue,
            arguments: arguments.merging([
                "_execution": .object(["mode": .string("commit")]),
            ]) { _, new in new },
        )

        #expect(missingMode.isError == true)
        #expect(previewWithConfirmation.isError == true)
        #expect(commitWithoutConfirmation.isError == true)
        #expect(missingMode.structuredContent?.objectValue?["error"]?.objectValue?["code"] == .string("invalid_arguments"))

        await connection.close()
    }

    @Test func CLIAndMCPShareConfirmationAndReplayAcrossExecutors() async throws {
        let databaseURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppDabCrossInterfaceTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("audit.sqlite")
        let runner = CLIRunner(executor: Executor(
            dataProvider: MockAutomationDataProvider(),
            auditStore: AutomationSQLiteAuditStore(databaseURL: databaseURL),
        ))
        let cliArguments = ["appVersion", "create", "--account-id", "account-1", "--app-id", "app-1",
                            "--platform", "iOS", "--version", "2.0", "--format", "json"]
        let preview = await runner.run(arguments: cliArguments + ["--preview"])
        #expect(preview.exitCode == 0)
        let envelope = try JSONSerialization.jsonObject(with: Data(preview.standardOutput.utf8)) as? [String: Any]
        let plan = envelope?["plan"] as? [String: Any]
        let fingerprint = try #require(plan?["confirmationFingerprint"] as? String)
        let connection = try await makeConnection(databaseURL: databaseURL)
        let arguments: [String: Value] = [
            "accountID": .string("account-1"),
            "appID": .string("app-1"),
            "platform": .string("IOS"),
            "version": .string("2.0"),
            "_execution": .object([
                "mode": .string("commit"),
                "confirmationFingerprint": .string(fingerprint),
                "idempotencyKey": .string("cross-interface-key"),
            ]),
        ]
        let commit = try await connection.callTool(name: "create_app_version", arguments: arguments)
        #expect(commit.isError != true)
        let receipt = try #require(commit.structuredContent?.objectValue?["receipt"])
        let replay = await runner.run(arguments: cliArguments + ["--confirm", fingerprint, "--idempotency-key", "cross-interface-key"])
        #expect(replay.exitCode == 0)
        let replayEnvelope = try JSONDecoder().decode(Value.self, from: Data(replay.standardOutput.utf8))
        #expect(replayEnvelope.objectValue?["receipt"] == receipt)
        await connection.close()
    }

    private func makeConnection(
        dataProvider: any AutomationDataProviding = MockAutomationDataProvider(),
        registry: AutomationRegistry = .standard,
        clientCapabilities: Client.Capabilities = .init(),
        protocolMode: Client.ProtocolMode = .handshake,
        databaseURL: URL? = nil,
        makeExecutor: (@Sendable () -> Executor)? = nil,
    ) async throws -> MCPTestConnection {
        let store = AutomationSQLiteAuditStore(
            databaseURL: databaseURL ?? FileManager.default.temporaryDirectory
                .appendingPathComponent("AppDabMCPTests-\(UUID().uuidString)", isDirectory: true)
                .appendingPathComponent("audit.sqlite"),
        )
        let appDabServer = MCPServer(
            makeExecutor: makeExecutor ?? {
                Executor(dataProvider: dataProvider, registry: registry, auditStore: store)
            },
            registry: registry,
            version: "test-version",
        )
        let server = await appDabServer.makeServer()
        let client = Client(
            name: "AppDabMCPTests",
            version: "1.0",
            capabilities: clientCapabilities,
            configuration: .init(protocolMode: protocolMode),
        )
        let transports = InMemoryTransport.makePair()

        try await server.start(transport: transports.server)
        let initializeResult = try await client.connect(transport: transports.client)
        return MCPTestConnection(
            server: server,
            client: client,
            initializeResult: initializeResult,
        )
    }

    private func textEnvelope(_ result: CallTool.Result) throws -> Value {
        let text = try #require(result.content.compactMap { content -> String? in
            if case let .text(text, _, _) = content {
                text
            } else {
                nil
            }
        }.first)
        return try JSONDecoder().decode(Value.self, from: Data(text.utf8))
    }
}

private let mcpFixtureWriteID = AutomationActionID(rawValue: "_mcp_fixture_write")

private struct MCPFixtureWriteInput: AutomationActionInput {
    let targetID: String
    let value: String

    init(arguments: [String: JSONValue]) throws(AutomationActionError) {
        let arguments = try Arguments(
            arguments,
            allowedKeys: ["targetID", "value"],
        )
        targetID = try arguments.requiredString("targetID")
        value = try arguments.requiredString("value")
    }
}

private struct MCPFixtureWriteOutput: Codable, Equatable, Sendable {
    let targetID: String
    let value: String
}

private struct MCPFixtureWriteAction: GuardedAutomationAction {
    static let descriptor = AutomationActionDescriptor(
        id: mcpFixtureWriteID,
        title: "MCP Fixture Write",
        description: "Verify guarded MCP write execution.",
        inputSchema: Schema.object(
            properties: [
                "targetID": Schema.string(description: "Fixture target."),
                "value": Schema.string(description: "Fixture value."),
            ],
            required: ["targetID", "value"],
        ),
        outputSchema: Schema.object(properties: [
            "targetID": Schema.string(description: "Fixture target."),
            "value": Schema.string(description: "Fixture value."),
        ], required: ["targetID", "value"]),
        outputType: "fixture",
        safety: .write,
    )

    init() {}

    func perform(
        input _: MCPFixtureWriteInput,
        dataProvider _: any AutomationDataProviding,
    ) async throws -> MCPFixtureWriteOutput {
        throw AutomationExecutionError.unsupportedExecutionMode(
            action: Self.descriptor.id.rawValue,
            mode: .execute,
        )
    }

    func prepareMutation(
        input: MCPFixtureWriteInput,
        dataProvider _: any AutomationDataProviding,
    ) async throws -> AutomationMutationPreparation {
        .init(
            targetIdentifiers: [input.targetID],
            redactedSummary: "Update MCP fixture \(input.targetID).",
            remotePreconditions: [:],
        )
    }

    func commitMutation(
        input: MCPFixtureWriteInput,
        plan _: AutomationMutationPlan,
        dataProvider _: any AutomationDataProviding,
    ) async throws -> MCPFixtureWriteOutput {
        .init(targetID: input.targetID, value: input.value)
    }

    func summary(for output: MCPFixtureWriteOutput) -> String {
        "Updated MCP fixture \(output.targetID)."
    }

    func data(for output: MCPFixtureWriteOutput) throws -> JSONValue {
        try JSONValue.fromEncodable(output)
    }

    func redactedReplayData(for output: MCPFixtureWriteOutput) throws -> JSONValue {
        try JSONValue.fromEncodable(output)
    }
}

private struct MCPTestConnection {
    let server: Server
    let client: Client
    let initializeResult: Client.ConnectionInfo

    func callTool(
        name: String,
        arguments: [String: Value] = [:],
    ) async throws -> CallTool.Result {
        try await client.callTool(
            name: name,
            arguments: arguments,
        )
    }

    func close() async {
        await client.disconnect()
        await server.stop()
    }
}
