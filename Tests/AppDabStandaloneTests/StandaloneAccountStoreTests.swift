import AppDabAutomation
@testable import AppDabStandalone
import ConnectAccounts
import ConnectKeychain
import CryptoKit
import Foundation
import Security
import Testing

struct StandaloneAccountStoreTests {
    @Test func signedDistributionUsesAppDabAccountsWithoutMixingStandaloneCredentials() async throws {
        let keychain = InMemoryKeychain()
        let appStore = StandaloneAccountStore(keychain: keychain, configuration: .sharedAppDab)
        let sourceStore = StandaloneAccountStore(keychain: keychain, configuration: .standalone)
        let apiKey = try makeAPIKey()
        try await appStore.saveAPIKey(apiKey)
        #expect(try await sourceStore.loadAPIKeys().isEmpty)
        let anotherInvocation = StandaloneAccountStore(keychain: keychain, configuration: .sharedAppDab)
        #expect(try await anotherInvocation.loadAPIKeys() == [apiKey])
        #expect(keychain.servicesWritten == ["AppDab"])
        _ = try await anotherInvocation.removeAPIKey(accountID: apiKey.id)
        #expect(try await StandaloneAccountStore(keychain: keychain, configuration: .sharedAppDab).loadAPIKeys().isEmpty)
    }

    @Test func savesListsAndRemovesStandaloneAccounts() async throws {
        let keychain = InMemoryKeychain()
        let store = StandaloneAccountStore(keychain: keychain)
        let apiKey = try makeAPIKey()

        try await store.saveAPIKey(apiKey)

        #expect(try await store.loadAPIKeys() == [apiKey])
        #expect(try await store.removeAPIKey(accountID: apiKey.id) == apiKey)
        let remainingAccounts = try await store.loadAPIKeys()
        #expect(remainingAccounts.isEmpty)
    }

    @Test func removingAnUnknownAccountExplainsWhichAccountWasMissing() async {
        let store = StandaloneAccountStore(keychain: InMemoryKeychain())

        await #expect(throws: StandaloneAccountStoreError.accountNotFound("missing")) {
            try await store.removeAPIKey(accountID: "missing")
        }
    }

    @Test func concurrentCredentialLookupsShareOneKeychainRead() async throws {
        let keychain = InMemoryKeychain()
        let seedStore = StandaloneAccountStore(keychain: keychain)
        let apiKey = try makeAPIKey()
        try await seedStore.saveAPIKey(apiKey)
        let initialReadCount = keychain.listReadCount
        let store = StandaloneAccountStore(keychain: keychain)
        try await withThrowingTaskGroup(of: [APIKey].self) { group in
            for _ in 0 ..< 20 {
                group.addTask { try await store.loadAPIKeys() }
            }
            for try await keys in group {
                #expect(keys == [apiKey])
            }
        }
        #expect(keychain.listReadCount == initialReadCount + 1)
        _ = try await store.removeAPIKey(accountID: apiKey.id)
        #expect(try await store.loadAPIKeys().isEmpty)
        try await store.saveAPIKey(apiKey)
        #expect(try await store.loadAPIKeys() == [apiKey])
        #expect(keychain.listReadCount == initialReadCount + 1)

        let nextInvocation = StandaloneAccountStore(keychain: keychain)
        #expect(try await nextInvocation.loadAPIKeys() == [apiKey])
        #expect(keychain.listReadCount == initialReadCount + 2)
    }

    @Test func newRequestExecutorsObserveAccountsAddedAndRemovedExternally() async throws {
        let keychain = InMemoryKeychain()
        let makeAccountStore: @Sendable () -> StandaloneAccountStore = {
            StandaloneAccountStore(keychain: keychain, configuration: .sharedAppDab)
        }
        let makeExecutor = StandaloneAutomationExecutor.makeFactory(
            makeAccountStore: makeAccountStore,
            auditStore: AutomationSQLiteAuditStore(databaseURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
        )
        let first = makeExecutor()
        #expect(try await first.execute(ListAccountsAction.self, input: .init()).isEmpty)

        let apiKey = try makeAPIKey()
        try await makeAccountStore().saveAPIKey(apiKey)
        #expect(try await first.execute(ListAccountsAction.self, input: .init()).isEmpty)
        let second = makeExecutor()
        #expect(try await second.execute(ListAccountsAction.self, input: .init()).map(\.accountID) == [apiKey.id])

        _ = try await makeAccountStore().removeAPIKey(accountID: apiKey.id)
        #expect(try await makeExecutor().execute(ListAccountsAction.self, input: .init()).isEmpty)
    }

    private func makeAPIKey() throws -> APIKey {
        try APIKey(
            name: "Example Team",
            keyId: "TESTKEY123",
            issuerId: UUID().uuidString,
            privateKey: P256.Signing.PrivateKey().pemRepresentation,
        )
    }
}

private final class InMemoryKeychain: KeychainProtocol, @unchecked Sendable {
    private var passwords = [String: [GenericPassword]]()
    private(set) var servicesWritten = [String]()
    private(set) var listReadCount = 0

    func addCertificate(certificate _: SecCertificate, named _: String) throws {
        fatalError("Certificates are not used by CLI account storage.")
    }

    func hasCertificate(serialNumber _: String) async throws -> Bool {
        false
    }

    func hasCertificates(serialNumbers _: [String]) throws -> [String: Bool] {
        [:]
    }

    func createPrivateKey(labeled _: String) throws -> SecKey {
        fatalError("Keys are not used by CLI account storage.")
    }

    func createPublicKey(from _: SecKey) throws -> (key: SecKey, data: Data) {
        fatalError("Keys are not used by CLI account storage.")
    }

    func getGenericPassword(forService service: String, account: String) throws -> GenericPassword? {
        passwords[service, default: []].first(where: { $0.account == account })
    }

    func listGenericPasswords(forService service: String) throws -> [GenericPassword] {
        listReadCount += 1
        return passwords[service, default: []]
    }

    func addGenericPassword(forService service: String, password: GenericPassword) throws {
        servicesWritten.append(service)
        passwords[service, default: []].append(password)
    }

    func updateGenericPassword(forService service: String, password: GenericPassword) throws {
        guard let index = passwords[service, default: []].firstIndex(where: { $0.account == password.account }) else {
            fatalError("Account must exist before it is updated.")
        }
        passwords[service, default: []][index] = password
    }

    func deleteGenericPassword(forService service: String, password: GenericPassword) throws {
        passwords[service, default: []].removeAll(where: { $0.account == password.account })
    }
}
