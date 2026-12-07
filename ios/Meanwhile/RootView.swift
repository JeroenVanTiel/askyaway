import SwiftUI
import MeanwhileKit

/// App shell root (S15). S09 replaces the body with onboarding and the main screen.
struct RootView: View {
    var body: some View {
        Text(verbatim: "Meanwhile")
            .font(.largeTitle.bold())
            .accessibilityIdentifier("root.title")
    }
}
