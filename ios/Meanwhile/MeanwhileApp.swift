import SwiftUI
import SwiftData
import MeanwhileKit

@main
struct MeanwhileApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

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
        _model = State(initialValue: model)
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
                .onAppear { delegate.model = model }
                #if DEBUG
                .task { await DebugTestMoment.deliverIfRequested(model) }
                #endif
                .modelContainer(model.store.container)
        }
    }
}
