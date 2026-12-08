import SwiftUI
import SwiftData
import MeanwhileKit

@main
struct MeanwhileApp: App {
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
                             http: AppConfig.networkEnabled ? URLSessionHTTPClient() : nil)
        #if DEBUG || PERF_SEED
        DebugLaunch.seedIfRequested(model)
        #endif
        _model = State(initialValue: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .modelContainer(model.store.container)
        }
    }
}
