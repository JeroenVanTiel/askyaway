import SwiftUI
import SwiftData
import MeanwhileKit

@main
struct MeanwhileApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel
    @State private var store: Store

    init() {
        #if DEBUG || PERF_SEED
        DebugLaunch.resetIfRequested()
        #endif
        let container: ModelContainer
        do {
            container = try PlaceStore.makeContainer()
        } catch {
            // The store could not open (e.g. no space left); run in memory rather than crash.
            container = try! PlaceStore.makeContainer(inMemory: true)
        }
        let model = AppModel(store: PlaceStore(container: container), settings: .shared,
                             cache: AppGroup.placeFileCache(),
                             http: AppConfig.networkEnabled ? URLSessionHTTPClient() : nil,
                             push: LoggingPushTransport(), notificationCenter: Self.notificationCenter())
        #if DEBUG || PERF_SEED
        DebugLaunch.seedIfRequested(model)
        #endif
        var forcePremium = false
        #if DEBUG || PERF_SEED
        forcePremium = DebugLaunch.premium
        #endif
        let store = Store(forcePremium: forcePremium)
        model.isPremium = store.isPremium
        store.onTierChange = { [weak model] in model?.isPremium = $0 }
        _model = State(initialValue: model)
        _store = State(initialValue: store)
    }

    /// The system notification center, except in seeded UI-test launches, which would otherwise be
    /// interrupted by the permission prompt (`-systemNotifications` opts back in).
    @MainActor
    private static func notificationCenter() -> NotificationCenterClient {
        #if DEBUG || PERF_SEED
        if DebugLaunch.seedFixtures && !DebugLaunch.systemNotifications {
            return InMemoryNotificationCenter(status: .authorized)
        }
        #endif
        return SystemNotificationCenter()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(store)
                .task {
                    store.startObserving()
                    try? await store.loadProducts()
                    await store.refreshEntitlements()
                }
                .onAppear { delegate.model = model }
                #if DEBUG
                .task { await DebugTestMoment.deliverIfRequested(model) }
                #endif
                .modelContainer(model.store.container)
        }
    }
}
