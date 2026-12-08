import SwiftUI
import MeanwhileKit

/// First run (REQ-ONB-001). Adding the first place moves the root to the widget prompt.
struct OnboardingScreen: View {
    var body: some View {
        PlaceForm()
    }
}

/// Adding someone from the main screen: the same form in a sheet.
struct AddPlaceSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlaceForm { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // The symbol's own accessibility label ("Close") is used; no catalogue key needed.
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                    }
                }
        }
    }
}

/// Widget explainer after the first place (REQ-ONB-002), with "Later".
struct WidgetPromptScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Image(systemName: "apps.iphone")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(verbatim: Copy.text("onb.widget_title"))
                .font(.largeTitle.bold())
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("widget.title")
            Text(verbatim: Copy.text("onb.widget_body"))
                .font(.title3)
                .foregroundStyle(Theme.inkSecondary)
            Spacer()
            Button {
                model.showWidgetPrompt = false
            } label: {
                Text(verbatim: Copy.text("onb.widget_later"))
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("widget.later")
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.background.ignoresSafeArea())
    }
}
