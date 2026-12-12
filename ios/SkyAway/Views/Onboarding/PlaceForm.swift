import SwiftUI
import SkyAwayKit

/// "Who do you miss?" (UI example 1, REQ-ONB-001, REQ-PLC-001): a name, an on-device city search
/// with local times, a live preview of the chosen city's sky, and one button "Show their sky".
/// No account and no permission prompt. Used for the first run and for adding someone later.
struct PlaceForm: View {
    @Environment(AppModel.self) private var model
    var onAdded: () -> Void = {}

    @State private var name = ""
    @State private var cities = CitySearchModel()
    @FocusState private var focus: Field?

    enum Field { case name, city }

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && cities.selected != nil
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(verbatim: Copy.text("web.brand"))
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: Copy.text("onb.title"))
                        .font(.largeTitle.bold())
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("onb.title")
                    nameField
                    cityField(now: context.date)
                    if let city = cities.selected {
                        PlacePreview(city: PlaceCity(city), now: context.date)
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 24)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            // While results show, the footer would ride above the keyboard and cover them; its
            // button is disabled then anyway (picking a city closes the list).
            .safeAreaInset(edge: .bottom) { if cities.results.isEmpty { footer } }
        }
        .background(Theme.background.ignoresSafeArea())
        .task {
            await cities.load()
            if let search = cities.search { model.deriveHomeCityIfNeeded(using: search) }
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: Copy.text("onb.name_label")).font(.headline).foregroundStyle(Theme.ink)
            TextField(text: $name) { Text(verbatim: Copy.text("onb.name_placeholder")) }
                .textContentType(.name)
                .submitLabel(.next)
                .onSubmit { focus = .city }
                .focused($focus, equals: .name)
                .modifier(FieldStyle(focused: focus == .name))
                .accessibilityIdentifier("onb.name")
            if let hint = Copy.optional(Copy.Keys.nameHint) {
                Text(verbatim: hint).font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    private func cityField(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: Copy.text("onb.city_label")).font(.headline).foregroundStyle(Theme.ink)
            TextField(text: $cities.query) { Text(verbatim: Copy.text("onb.city_placeholder")) }
                .textContentType(.addressCity)
                .autocorrectionDisabled()
                .focused($focus, equals: .city)
                .modifier(FieldStyle(focused: focus == .city))
                .accessibilityIdentifier("onb.city")
            if !cities.results.isEmpty {
                CityResultsList(results: cities.results, query: cities.query, now: now) { city in
                    cities.select(city)
                    focus = nil
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Button {
                guard let city = cities.selected else { return }
                if (try? model.addPlace(name: name, city: PlaceCity(city))) != nil { onAdded() }
            } label: {
                Text(verbatim: Copy.text("onb.cta"))
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!canSubmit)
            .accessibilityIdentifier("onb.cta")
            if let note = Copy.optional(Copy.Keys.privacyNote) {
                Text(verbatim: note)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 12)
        .background(Theme.background)
    }
}

/// Search results: city (matched part in bold), region or country, and the local time there.
struct CityResultsList: View {
    var results: [CityResult]
    var query: String
    var now: Date
    var onSelect: (CityResult) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(results.enumerated()), id: \.element.id) { index, city in
                if index > 0 { Divider().overlay(Theme.hairline) }
                Button { onSelect(city) } label: { row(city) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("onb.result")
            }
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.hairline) }
    }

    private func row(_ city: CityResult) -> some View {
        let tz = TimeZone(identifier: city.tz) ?? .gmt
        let time = Formatting.clock(now, tz)
        let timeText = Copy.optional(Copy.Keys.resultNow, ["time": time]) ?? time
        let region = Formatting.regionAndCountry(admin1: city.admin1, country: city.country)
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            (highlighted(city.name) + Text(verbatim: " ") + Text(verbatim: region).foregroundColor(Theme.inkSecondary))
                .font(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: timeText)
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(Theme.inkSecondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The typed prefix in bold, the rest regular ("**Vanc**ouver").
    private func highlighted(_ name: String) -> Text {
        let typed = query.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty,
              let range = name.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) else {
            return Text(verbatim: name).fontWeight(.semibold)
        }
        return Text(verbatim: String(name[range])).fontWeight(.bold) + Text(verbatim: String(name[range.upperBound...]))
    }
}

/// The chosen city's sky right now (cached place file if any, otherwise the clear sky from the sun
/// model), with the caption, the local time and the temperature when known.
struct PlacePreview: View {
    @Environment(AppModel.self) private var model
    var city: PlaceCity
    var now: Date

    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 56

    var body: some View {
        let file = (try? model.cache.load(cityId: city.id))?.place
        let sky = file.flatMap { try? PlaceSky.sky(for: $0, at: now) } ?? SkyPanelModel.clearSky(city, now)
        let temperature = file.map { TemperatureFormat.string(celsius: SkyPanelModel.currentTemperature($0, now: now), unit: model.temperatureUnit) }
        let caption = Copy.text("onb.preview_caption", ["city": city.name])
        let time = Formatting.clock(now, city.timeZone)
        MinimumAspectLayout(ratio: 2) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: caption).font(.subheadline.weight(.semibold))
                        .singleLine()
                    Text(verbatim: time)
                        .font(.system(size: timeSize, weight: .regular))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                Spacer(minLength: 8)
                if let temperature {
                    Text(verbatim: temperature).font(.system(size: 30)).monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Theme.onSky)
            .shadow(color: Theme.skyTextShadow, radius: 6)
            .padding(.horizontal, 20) // room for the caption beside the temperature
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .background { AnimatedSky(sky: sky, shape: .wide, ground: city.skyGround, scrim: .top) }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [caption, time, temperature].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityIdentifier("onb.preview")
    }
}

struct FieldStyle: ViewModifier {
    var focused: Bool

    func body(content: Content) -> some View {
        content
            .font(.title3)
            .padding(.horizontal, 20)
            .frame(minHeight: 56)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(focused ? Theme.accent : Theme.outline, lineWidth: focused ? 2 : 1)
            }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.onAccent)
            .background(Theme.accent.opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
