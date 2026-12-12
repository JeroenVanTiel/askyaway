import SwiftUI
import SkyAwayKit

/// Settings (REQ-SET-001): home city, temperature unit, the people (rename, reorder, delete, photo,
/// per-place waking hours and awake reminder), default waking hours, per-type notification toggles,
/// restore purchases, About with attribution, and the privacy policy.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var restoring = false
    @State private var restoreOutcome: Store.RestoreOutcome?
    @State private var showManageSubscriptions = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        HomeCityPicker()
                    } label: {
                        LabeledContent {
                            Text(verbatim: model.homeCity?.name ?? "")
                        } label: {
                            Text(verbatim: Copy.text("set.home_city"))
                        }
                    }
                    .accessibilityIdentifier("set.home_city")

                    Picker(selection: $model.temperatureUnit) {
                        Text(verbatim: Copy.text("set.unit_celsius")).tag(TemperatureUnit.celsius)
                        Text(verbatim: Copy.text("set.unit_fahrenheit")).tag(TemperatureUnit.fahrenheit)
                    } label: {
                        Text(verbatim: Copy.text("set.temperature_unit"))
                    }
                    .accessibilityIdentifier("set.unit")

                    // The app follows the iOS language; this opens the app's own iOS settings page,
                    // where iOS shows the per-app Language choice (owner decision 2026-12-12).
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        LabeledContent {
                            Text(verbatim: Self.currentLanguageName).foregroundStyle(Theme.inkSecondary)
                        } label: {
                            Text(verbatim: Copy.text("set.language")).foregroundStyle(Theme.ink)
                        }
                    }
                    .accessibilityIdentifier("set.language")
                }

                PeopleSection()

                Section {
                    WakingWindowRow(title: Copy.optional(Copy.Keys.defaultWakingWindow),
                                    window: Binding(get: { model.defaultWakingWindow },
                                                    set: { model.defaultWakingWindow = $0 }))
                        .accessibilityIdentifier("set.waking.default")
                } header: {
                    Text(verbatim: Copy.text("set.waking_window"))
                }

                NotificationTogglesSection()

                Section {
                    Button {
                        Task {
                            restoring = true
                            restoreOutcome = await store.restore()
                            restoring = false
                        }
                    } label: {
                        HStack {
                            Text(verbatim: Copy.text("set.restore_purchases"))
                            Spacer(minLength: 0)
                            if restoring { ProgressView() }
                        }
                    }
                    .disabled(restoring)
                    .accessibilityIdentifier("set.restore")
                    if let restoreOutcome {
                        Text(verbatim: Copy.text(Self.restoreKey(restoreOutcome)))
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                            .accessibilityIdentifier("set.restore.outcome")
                    }
                    if store.hasActiveSubscription {
                        Button {
                            showManageSubscriptions = true
                        } label: {
                            Text(verbatim: Copy.text("set.manage_subscription"))
                        }
                        .accessibilityIdentifier("set.manage_subscription")
                    }
                    if FeedbackMail.canSend, let mail = FeedbackMail.url() {
                        Button {
                            openURL(mail)
                        } label: {
                            Text(verbatim: Copy.text("set.feedback"))
                        }
                        .accessibilityIdentifier("set.feedback")
                    }
                    NavigationLink {
                        AboutScreen()
                    } label: {
                        Text(verbatim: Copy.text("set.about"))
                    }
                    .accessibilityIdentifier("set.about")
                    Link(destination: AppConfig.privacyPolicyURL) {
                        Text(verbatim: Copy.text("set.privacy"))
                    }
                    .accessibilityIdentifier("set.privacy")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                PlaceSettingsScreen(placeID: id)
            }
            .navigationTitle(Text(verbatim: Copy.text("set.title")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // The symbol's own accessibility label ("Close") is used.
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityIdentifier("set.close")
                }
            }
        }
        .modifier(DeletePlaceConfirmation())
        .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        .task { await model.refreshNotificationStatus() }
    }
}

extension SettingsScreen {
    /// The language the app runs in, named in that language ("English", "Nederlands").
    static var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func restoreKey(_ outcome: Store.RestoreOutcome) -> String {
        switch outcome {
        case .restored: return "set.restore_done"
        case .nothingFound: return "set.restore_none"
        case .failed: return "set.restore_failed"
        }
    }
}

/// Start and end of a waking window as two time pickers ("07:00" to "23:00").
struct WakingWindowRow: View {
    var title: String?
    @Binding var window: WakingWindow

    var body: some View {
        HStack(spacing: 8) {
            if let title {
                Text(verbatim: title).font(.subheadline).singleLine()
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            DatePicker(selection: minutes(\.start), displayedComponents: .hourAndMinute) { EmptyView() }
                .labelsHidden()
            Text(verbatim: "\u{2013}").accessibilityHidden(true)
            DatePicker(selection: minutes(\.end), displayedComponents: .hourAndMinute) { EmptyView() }
                .labelsHidden()
        }
        // Wall-clock minutes are stored; the pickers run in UTC so no zone shifts them.
        .environment(\.timeZone, .gmt)
        .environment(\.locale, Locale(identifier: "en_GB"))
    }

    private func minutes(_ key: WritableKeyPath<WakingWindow, Int>) -> Binding<Date> {
        Binding(
            get: { Date(timeIntervalSince1970: TimeInterval(window[keyPath: key] % 1440) * 60) },
            set: { date in
                var w = window
                w[keyPath: key] = Int(date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400) / 60)
                window = w
            })
    }
}

/// One toggle per moment type, labelled by `set.notify.<type>`; a type
/// without a label is not shown, and the section is hidden until at least one exists.
struct NotificationTogglesSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let labelled = NotificationPreferences.types.compactMap { type in
            Copy.optional(Copy.Keys.notifyToggle(type)).map { (type, $0) }
        }
        if !labelled.isEmpty {
            Section {
                if model.notificationsDenied {
                    // REQ-SET-001: say that nothing is delivered and offer the app's page in Settings.
                    VStack(alignment: .leading, spacing: 8) {
                        Label {
                            Text(verbatim: Copy.text("set.notifications_off"))
                        } icon: {
                            Image(systemName: "bell.slash")
                        }
                        .foregroundStyle(Theme.ink)
                        Button {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Text(verbatim: Copy.text("set.open_settings"))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("set.open_settings")
                    }
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("set.notifications_off")
                }
                ForEach(labelled, id: \.0) { type, label in
                    Toggle(isOn: Binding(get: { model.notifications.isEnabled(type) },
                                         set: { model.notifications.set(type, $0) })) {
                        Text(verbatim: label)
                            .singleLine()
                            // Shown as not delivering while permission is off; the choice is kept.
                            .foregroundStyle(model.notificationsDenied ? Theme.inkSecondary : Theme.ink)
                    }
                }
            } header: {
                Text(verbatim: Copy.text("set.notifications"))
            } footer: {
                WarningsNote()
            }
        }
    }
}

/// REQ-MOM-006: warnings and earthquakes are for information only. Shown under the notification
/// toggles and in About; nothing when the string is missing.
struct WarningsNote: View {
    var body: some View {
        if let note = Copy.optional(Copy.Keys.warningsNote) {
            Text(verbatim: note)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("set.warnings_note")
        }
    }
}

/// Changing the home city with the same on-device search as onboarding.
struct HomeCityPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var cities = CitySearchModel(limit: 8)

    var body: some View {
        TimelineView(.everyMinute) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TextField(text: $cities.query) { Text(verbatim: Copy.text("onb.city_placeholder")) }
                        .autocorrectionDisabled()
                        .modifier(FieldStyle(focused: true))
                        .accessibilityIdentifier("set.home_city.search")
                    if !cities.results.isEmpty {
                        CityResultsList(results: cities.results, query: cities.query, now: context.date) { city in
                            model.homeCity = PlaceCity(city)
                            dismiss()
                        }
                    }
                }
                .padding(Theme.gutter)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Text(verbatim: Copy.text("set.home_city")))
        .task { await cities.load() }
    }
}

/// About and attribution (spec §5): the data sources with links and licences, the place files'
/// own attribution lines, and the privacy policy.
struct AboutScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let body = Copy.optional(Copy.Keys.aboutBody) {
                Section { Text(verbatim: body) }
            }
            Section { WarningsNote() }
            Section {
                ForEach(Attribution.all) { source in
                    Link(destination: source.url) {
                        LabeledContent {
                            Text(verbatim: source.licence)
                        } label: {
                            Text(verbatim: source.name)
                        }
                    }
                    .accessibilityIdentifier("about.\(source.name)")
                }
            }
            let lines = Array(Set(model.files.values.flatMap { $0.attribution ?? [] })).sorted()
            if !lines.isEmpty {
                Section {
                    ForEach(lines, id: \.self) { Text(verbatim: $0).font(.footnote) }
                }
            }
            Section {
                Link(destination: AppConfig.privacyPolicyURL) { Text(verbatim: Copy.text("set.privacy")) }
            }
        }
        .navigationTitle(Text(verbatim: Copy.text("set.about")))
    }
}
