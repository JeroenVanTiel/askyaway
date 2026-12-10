import SwiftUI
import MeanwhileKit

/// Onboarding until the first place exists (REQ-ONB-001), then the widget prompt once
/// (REQ-ONB-002), then the main screen. Renders from the cache first and refreshes in the
/// background (REQ-SKY-004).
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if model.showsOnboarding {
                OnboardingScreen()
            } else if model.showWidgetPrompt {
                WidgetPromptScreen()
            } else {
                MainScreen()
            }
        }
        .task { await model.refresh(trigger: .scheduled) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await model.refreshNotificationStatus()
                    await model.refresh(trigger: .foreground)
                }
            }
        }
    }
}
