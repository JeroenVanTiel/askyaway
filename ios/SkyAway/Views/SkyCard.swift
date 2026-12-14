import SwiftUI
import UniformTypeIdentifiers
import SkyAwayKit

/// What the sky card shows (REQ-MOM-005, UI example 4). The headline uses the display name on this
/// screen only; the card image and the share payload never contain it.
struct SkyCardModel {
    var cityId: String
    var cityName: String
    var localTime: String
    var temperature: String?
    var sky: SkyExpected
    /// "It has started to snow where Lena is." (on screen only).
    var headline: String
    /// "First snow in Kraków".
    var detail: String?
    /// Big title on the card, "First snow".
    var cardTitle: String?
    var signature: String?
    var defaultLine: String
    /// REQ-MOM-006: "For information only…" on storm, earthquake and hazard_alert cards; nil otherwise.
    var warningNote: String? = nil
    /// Landscape and seed of the city's sky.
    var ground: SkyGround = .default
    /// False for Send this sky (REQ-DAY-008): no "A moment" eyebrow.
    var isMoment = true

    static func make(type: String, place: Place, file: PlaceFile?, now: Date, unit: TemperatureUnit) -> SkyCardModel {
        let city = place.city
        let args = ["name": place.name, "city": city.name]
        let sky = (file.flatMap { try? PlaceSky.sky(for: $0, at: now) }) ?? SkyPanelModel.clearSky(city, now)
        let tempC = file.map { SkyPanelModel.currentTemperature($0, now: now) }
        return SkyCardModel(
            cityId: city.id, cityName: city.name, localTime: Formatting.clock(now, city.timeZone),
            temperature: tempC.map { TemperatureFormat.string(celsius: $0, unit: unit) }, sky: sky,
            headline: Copy.optional(MomentText.bodyKey(type), args) ?? "",
            detail: Copy.optional(MomentText.titleKey(type), args).flatMap { $0.contains("{") ? nil : $0 },
            cardTitle: Copy.optional(Copy.Keys.cardTitle(type)),
            signature: Copy.optional(Copy.Keys.cardSignature),
            defaultLine: Copy.optional(Copy.Keys.cardDefaultLine) ?? "",
            warningNote: MomentText.isWarning(type) ? Copy.optional(MomentText.warningNoteKey) : nil,
            ground: city.skyGround)
    }

    /// Send this sky (REQ-DAY-008): the place's current sky without a moment, titled with the weather
    /// summary. No detail and no warning note; no title or temperature without a place file.
    static func now(place: Place, file: PlaceFile?, now: Date, unit: TemperatureUnit) -> SkyCardModel {
        let city = place.city
        let sky = (file.flatMap { try? PlaceSky.sky(for: $0, at: now) }) ?? SkyPanelModel.clearSky(city, now)
        let tempC = file.map { SkyPanelModel.currentTemperature($0, now: now) }
        return SkyCardModel(
            cityId: city.id, cityName: city.name, localTime: Formatting.clock(now, city.timeZone),
            temperature: tempC.map { TemperatureFormat.string(celsius: $0, unit: unit) }, sky: sky,
            headline: Copy.optional(Copy.Keys.cardHeadlineNow, ["name": place.name]) ?? "",
            detail: nil,
            cardTitle: file.flatMap { Copy.optional(WeatherSummary.key(for: $0, at: now, sky: sky)) },
            signature: Copy.optional(Copy.Keys.cardSignature),
            defaultLine: Copy.optional(Copy.Keys.cardDefaultLine) ?? "",
            warningNote: nil,
            ground: city.skyGround,
            isMoment: false)
    }

    /// Every string drawn into the shared image.
    func imageTexts(message: String) -> [String] {
        [cityName, localTime, temperature, cardTitle, message, warningNote, signature].compactMap { $0 }.filter { !$0.isEmpty }
    }

    /// `https://<domain>/s/<city_id>` and nothing else.
    var shareURL: URL {
        AppConfig.siteBaseURL.appendingPathComponent("s").appendingPathComponent(cityId)
    }

    /// The text that goes to the messenger: the user's line, then the link.
    func shareText(message: String) -> String {
        let line = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? shareURL.absoluteString : "\(line)\n\(shareURL.absoluteString)"
    }
}

/// The card drawn into the shared image: sky, city and time, temperature, title, the line and the
/// signature. Rendered on the device with ImageRenderer.
struct SkyCardImage: View {
    var model: SkyCardModel
    var message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.clear.aspectRatio(1.15, contentMode: .fit)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(verbatim: "\(model.cityName) · \(model.localTime)").font(.headline).monospacedDigit()
                        Spacer()
                        if let t = model.temperature { Text(verbatim: t).font(.title2).monospacedDigit() }
                    }
                    Spacer()
                    if let title = model.cardTitle {
                        Text(verbatim: title).font(.system(size: 44, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
                    }
                    Spacer()
                }
                .foregroundStyle(Theme.onSky)
                .shadow(color: Theme.skyTextShadow, radius: 6)
                .padding(24)
            }
            .background(SkyCanvas(sky: model.sky, shape: .wide, ground: model.ground, scrim: true))
            VStack(alignment: .leading, spacing: 6) {
                if !message.isEmpty {
                    Text(verbatim: message).font(.title3).foregroundStyle(Theme.onSky).lineLimit(3)
                }
                if let note = model.warningNote {
                    // Travels with the shared image, so a forwarded warning keeps its caveat.
                    Label {
                        Text(verbatim: note).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.onSky.opacity(0.85))
                    .accessibilityIdentifier("card.warning_note")
                }
                if let signature = model.signature {
                    Text(verbatim: signature).font(.subheadline).foregroundStyle(Theme.onSky.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .background(Theme.bandNight)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous))
    }

    @MainActor
    static func render(_ model: SkyCardModel, message: String, width: CGFloat = 360) -> UIImage? {
        let renderer = ImageRenderer(content: SkyCardImage(model: model, message: message).frame(width: width))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// The shared image as a Transferable PNG.
struct SkyCardPicture: Transferable {
    var png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
    }
}

/// "A moment" screen: headline, detail, the card, an editable one-line message and the OS share
/// sheet ("Send with your messenger").
struct SkyCardScreen: View {
    var model: SkyCardModel
    var onClose: () -> Void
    @State private var message: String
    @State private var picture: SkyCardPicture?

    init(model: SkyCardModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
        _message = State(initialValue: model.defaultLine)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    if model.isMoment, let eyebrow = Copy.optional(Copy.Keys.cardEyebrow) {
                        Text(verbatim: eyebrow).font(.callout).foregroundStyle(Theme.inkSecondary)
                    }
                    Spacer()
                    Button(action: onClose) {
                        if let label = Copy.optional(Copy.Keys.cardNotNow) {
                            Text(verbatim: label).font(.title3.weight(.medium))
                        } else {
                            Image(systemName: "xmark").font(.title3)
                        }
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(Text(verbatim: Copy.optional(Copy.Keys.cardNotNow) ?? Copy.text("onb.widget_later")))
                    .accessibilityIdentifier("card.close")
                }
                if !model.headline.isEmpty {
                    Text(verbatim: model.headline).font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("card.headline")
                }
                if let detail = model.detail {
                    Text(verbatim: detail).font(.title3).foregroundStyle(Theme.inkSecondary)
                }
                SkyCardImage(model: model, message: message)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("card.image")
                VStack(alignment: .leading, spacing: 8) {
                    if let label = Copy.optional(Copy.Keys.cardLineLabel) {
                        Text(verbatim: label).font(.headline).foregroundStyle(Theme.ink)
                    }
                    TextField("", text: $message)
                        .font(.title3)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.outline, lineWidth: 1))
                        .accessibilityLabel(Text(verbatim: Copy.optional(Copy.Keys.cardLineLabel) ?? ""))
                        .accessibilityIdentifier("card.line")
                        .onChange(of: message) { _, new in
                            if new.count > 120 { message = String(new.prefix(120)) } // one line
                        }
                }
                shareButton
                if let note = Copy.optional(Copy.Keys.cardSendNote) {
                    Text(verbatim: note).font(.footnote).foregroundStyle(Theme.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .task(id: message) { renderPicture() }
    }

    @ViewBuilder private var shareButton: some View {
        let label = Copy.optional(Copy.Keys.cardSend)
        let content = HStack(spacing: 10) {
            Image(systemName: "square.and.arrow.up")
            if let label { Text(verbatim: label) }
        }
        .font(.title3.weight(.semibold))
        .foregroundStyle(Theme.onAccent)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent))
        Group {
            if let picture {
                ShareLink(item: picture, message: Text(verbatim: model.shareText(message: message)),
                          preview: SharePreview(model.cardTitle ?? model.cityName,
                                                image: Image(uiImage: UIImage(data: picture.png) ?? UIImage()))) { content }
            } else {
                ShareLink(item: model.shareURL, message: Text(verbatim: model.shareText(message: message))) { content }
            }
        }
        .accessibilityLabel(Text(verbatim: label ?? model.shareURL.absoluteString))
        .accessibilityIdentifier("card.send")
    }

    private func renderPicture() {
        picture = SkyCardImage.render(model, message: message.trimmingCharacters(in: .whitespacesAndNewlines))
            .flatMap { $0.pngData() }.map(SkyCardPicture.init)
    }
}
