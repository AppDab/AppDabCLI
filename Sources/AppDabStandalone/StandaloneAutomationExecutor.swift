import AppDabAutomation
import AppDabServices
import Foundation

public enum StandaloneAutomationExecutor {
    public static func make() -> Executor {
        makeFactory()()
    }

    /// Each request receives its own account cache, while mutation state remains shared.
    public static func makeFactory() -> @Sendable () -> Executor {
        makeFactory(
            makeAccountStore: { StandaloneAccountStore() },
            auditStore: AutomationSQLiteAuditStore(databaseURL: auditDatabaseURL()),
        )
    }

    static func makeFactory(
        makeAccountStore: @escaping @Sendable () -> StandaloneAccountStore,
        auditStore: any AutomationAuditStoring,
    ) -> @Sendable () -> Executor {
        {
            let accountStore = makeAccountStore()
            let accountProvider = StoredAccountProvider(loadAPIKeys: accountStore.loadAPIKeys)
            let services = LiveServices(accountProvider: accountProvider)
            let dataProvider = ServiceAutomationDataProvider(
                services: services,
                accountStore: accountStore,
            )
            return Executor(dataProvider: dataProvider, auditStore: auditStore)
        }
    }

    private static func auditDatabaseURL() -> URL {
        let fileManager = FileManager.default
        let containerURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
        return containerURL
            .appendingPathComponent("AppDabCLI", isDirectory: true)
            .appendingPathComponent("dab-audit.sqlite")
    }
}
