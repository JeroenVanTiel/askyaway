import SwiftUI
import MeanwhileKit

/// Settings (REQ-SET-001): home city, temperature unit, default and per-place waking hours,
/// per-type notification toggles (stored; scheduling is S11), restore purchases (placeholder until
/// the paywall), About with attribution, and the privacy policy.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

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
                }

                Section {
                    WakingWindowRow(title: Copy.optional(Copy.Keys.defaultWakingWindow),
                                    window: Binding(get: { model.defaultWakingWindow },
                                                    set: { model.defaultWakingWindow = $0 }))
                        .accessibilityIdentifier("set.waking.default")
                    ForEach(model.places, id: \.id) { place in
                        WakingWindowRow(title: place.name,
                                        window: Binding(get: { place.wakingWindow(default: model.defaultWakingWindow) },
                                                        set: { try? model.setWakingWindow($0, for: place) }))
                            .accessibilityIdentifier("set.waking.place")
                        Toggle(isOn: Binding(get: { place.awakeReminder },
                                             set: { try? model.setAwakeReminder($0, for: place) })) {
                            Text(verbatim: Copy.optional(Copy.Keys.awakeToggle, ["name": place.name])
                                 ?? "\(place.name): \(Copy.text("badge.good_time"))")
                        }
                        .accessibilityIdentifier("set.awake.place")
                    }
                } header: {
                    Text(verbatim: Copy.text("set.waking_window"))
                }

                NotificationTogglesSection()

                Section {
                    Button {
                        // Placeholder: StoreKit restore arrives with the paywall.
                    } label: {
                        Text(verbatim: Copy.text("set.restore_purchases"))
                    }
                    .accessibilityIdentifier("set.restore")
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
    }
}

/// Start and end of a waking window as two time pickers ("07:00" to "23:00").
struct WakingWindowRow: View {
    var title: String?
    @Binding var window: WakingWindow

    var body: some View {
        HStack(spacing: 8) {
            if let title {
                Text(verbatim: title).frame(maxWidth: .infinity, alignment: .leading)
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
                ForEach(labelled, id: \.0) { type, label in
                    Toggle(isOn: Binding(get: { model.notifications.isEnabled(type) },
                                         set: { model.notifications.set(type, $0) })) {
                        Text(verbatim: label)
                    }
                }
            } header: {
                Text(verbatim: Copy.text("set.notifications"))
            }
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
