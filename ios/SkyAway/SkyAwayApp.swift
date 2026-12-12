import SwiftUI
import SwiftData
import SkyAwayKit

@main
struct SkyAwayApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel
    @State private var store: Store
    @Environment(\.scenePhase) private var scenePhase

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
        let notificationCenter = Self.notificationCenter()
        var networked = AppConfig.networkEnabled
        #if DEBUG || PERF_SEED
        if DebugLaunch.seedsPlaces { networked = false }
        #endif
        let model = AppModel(store: PlaceStore(container: container), settings: .shared,
                             cache: AppGroup.placeFileCache(),
                             http: networked ? URLSessionHTTPClient() : nil,
                             push: PushSetup.isEnabled ? FCMPushTransport() : LoggingPushTransport(),
                             notificationCenter: notificationCenter,
                             onNotificationsAuthorized: { PushRegistration.register() })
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
        store.trialReminder = TrialReminder(notifications: notificationCenter)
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

    /// Siri, Shortcuts and the control open a place through the app group (REQ-SYS-001, REQ-SYS-002).
    @MainActor
    private func openRequestedPlace() {
        guard let id = PlaceOpenRequest.take().flatMap(UUID.init(uuidString:)) else { return }
        model.open(placeId: id, momentId: nil)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(store)
                .task {
                    #if DEBUG || PERF_SEED
                    if DebugLaunch.hostsUnitTests { return }
                    #endif
                    store.startObserving()
                    try? await store.loadProducts()
                    await store.refreshEntitlements()
                }
                .onAppear {
                    delegate.model = model
                    openRequestedPlace()
                }
                .onReceive(NotificationCenter.default.publisher(for: PlaceOpenRequest.notification)) { _ in
                    openRequestedPlace()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { openRequestedPlace() }
                }
                #if DEBUG
                .task { await DebugTestMoment.deliverIfRequested(model) }
                #endif
                .modelContainer(model.store.container)
        }
    }
}
