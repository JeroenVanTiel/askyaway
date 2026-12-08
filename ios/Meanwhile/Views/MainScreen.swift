import SwiftUI
import MeanwhileKit

/// "Everyone" (UI example 2, REQ-SKY-002): a vertical list of sky panels, one per place. Tapping a
/// panel opens Their day. Renders from the cached place files; the clock ticks every minute.
struct MainScreen: View {
    @Environment(AppModel.self) private var model
    /// Injected clock for previews and tests; nil follows the real clock.
    var fixedNow: Date?

    @State private var path: [UUID] = []
    @State private var showSettings = false
    @State private var showAddPlace = false

    var body: some View {
        NavigationStack(path: $path) {
            TimelineView(.everyMinute) { context in
                content(now: fixedNow ?? context.date)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                TheirDayScreen(placeID: id, fixedNow: fixedNow)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsScreen()
        }
        .sheet(isPresented: $showAddPlace) {
            AddPlaceSheet()
        }
        .sheet(item: Bindable(model).presentedCard) { ref in
            if let card = model.cardModel(for: ref, now: fixedNow ?? Date()) {
                SkyCardScreen(model: card) { model.presentedCard = nil }
            }
        }
        .onChange(of: model.pendingNavigation) { _, target in
            guard let target else { return }
            path = [target.placeId]
            model.pendingNavigation = nil
        }
    }

    private func content(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                MainHeader(now: now, homeTimeZone: model.homeTimeZone) { showSettings = true }
                ForEach(model.places, id: \.id) { place in
                    Button {
                        path.append(place.id)
                    } label: {
                        SkyPanel(model: model.panelModel(for: place, now: now))
                    }
                    .buttonStyle(.plain)
                }
                AddSomeoneButton { showAddPlace = true }
                #if DEBUG || PERF_SEED
                LaunchProbe(ready: model.places.first.map { model.file(for: $0) != nil } ?? false)
                #endif
                #if DEBUG
                NotificationStatusProbe()
                #endif
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 32)
        }
    }
}

/// App name with the settings button, then the home date and "HH:mm where you are".
struct MainHeader: View {
    var now: Date
    var homeTimeZone: TimeZone
    var onSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Copy.text("web.brand"))
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.title2)
                        .foregroundStyle(Theme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text(verbatim: Copy.text("set.title")))
                .accessibilityIdentifier("main.settings")
            }
            ViewThatFits(in: .horizontal) {
                HStack {
                    dateText
                    Spacer()
                    whereYouAre
                }
                VStack(alignment: .leading, spacing: 4) {
                    dateText
                    whereYouAre
                }
            }
            .font(.body)
            .foregroundStyle(Theme.inkSecondary)
        }
        .padding(.top, 24)
    }

    private var dateText: some View {
        Text(verbatim: Formatting.longDate(now, homeTimeZone))
    }

    @ViewBuilder private var whereYouAre: some View {
        if let text = Copy.optional(Copy.Keys.whereYouAre, ["time": Formatting.clock(now, homeTimeZone)]) {
            Text(verbatim: text).monospacedDigit()
        }
    }
}

/// Outlined full-width "+ Add someone" button. Until the catalogue has the label, it shows the
/// plus sign alone and VoiceOver reads the onboarding question it opens.
struct AddSomeoneButton: View {
    var action: () -> Void

    var body: some View {
        let label = Copy.optional(Copy.Keys.addSomeone)
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                if let label { Text(verbatim: label) }
            }
            .font(.title3.weight(.medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                    .strokeBorder(Theme.outline, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label ?? Copy.text("onb.title")))
        .accessibilityIdentifier("main.add")
    }
}
