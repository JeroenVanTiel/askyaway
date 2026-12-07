import SwiftUI
import MeanwhileKit

/// The main screen; renders from the cache first and refreshes in the background (REQ-SKY-004).
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        MainScreen()
            .task { await model.refresh(trigger: .scheduled) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await model.refresh(trigger: .foreground) } }
            }
    }
}
