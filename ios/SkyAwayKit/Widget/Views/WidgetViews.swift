// Widget family views (T071), per "A Sky Away — UI example-png/5 · Widgets.png". They live in
// SkyAwayKit so the snapshot tests can render them (an app extension cannot be imported by tests);
// ios/SkyAwayWidget/Views/ only wraps them for WidgetKit (container background, family switch).
//
// Widgets are static frames: SkyCanvas without a clock. All copy comes from docs/strings through
// L10n; names, cities, times and temperatures are verbatim data.
import SwiftUI

/// What every family needs to render one entry.
public struct WidgetContent {
    public var model: WidgetEntryModel
    public var unit: TemperatureUnit

    public init(model: WidgetEntryModel, unit: TemperatureUnit) {
        self.model = model
        self.unit = unit
    }

    public var name: String { model.place?.name ?? "" }
    public var city: String { model.place?.city.name ?? "" }
    public var time: String { model.localTime }
    public var temperature: String? {
        model.frame?.tempC.map { TemperatureFormat.string(celsius: $0, unit: unit) }
    }
    public var summary: String? { model.frame?.summaryKey.map { L10n.string($0) } }
    /// Empty state (no place chosen): "Add someone in A Sky Away".
    public var emptyText: String { L10n.string("widget.empty", ["app": unbrokenBrand]) }
    /// Lock-screen families without premium (REQ-PLC-003): "Unlock in A Sky Away".
    public var lockedText: String { L10n.string("widget.locked", ["app": unbrokenBrand]) }
    /// The brand with no-break spaces, so a wrapped line never splits it ("in A / Sky Away").
    private var unbrokenBrand: String { L10n.string("web.brand").replacingOccurrences(of: " ", with: "\u{00A0}") }
    /// Medium status line: a recent moment, else the weather summary.
    public var statusLine: String? {
        if let moment = model.frame?.moment { return L10n.string(moment.key, moment.args) }
        return summary
    }

    /// "Mama, Cebu City, 23:40, 27°, Light rain tonight" (NFR-005), built on web.card.label.
    public var accessibilityLabel: String {
        let card = L10n.string("web.card.label", ["city": city, "time": time, "temp": temperature ?? "",
                                                  "summary": statusLine ?? ""])
        return "\(name), \(card)"
    }
}

/// How the system is rendering the home-screen families (REQ-SKY-005).
public enum WidgetStyle: Equatable, Sendable {
    /// Home screen and StandBy: the full-colour sky, full-bleed.
    case standard
    /// StandBy night mode (vibrant rendering): the system maps luminance to red, so the sky is dimmed
    /// to keep the room dark and the white text at 4.5:1 or better (NFR-005).
    case night

    /// Black over the sky in night mode; 0 otherwise.
    var dimming: Double { self == .night ? 0.8 : 0 }
}

/// The sky behind the home-screen families, with the text scrim for AA contrast (NFR-005).
public struct WidgetSkyBackground: View {
    public var model: WidgetEntryModel
    public var shape: SkyShape
    /// Used only for the empty state (no place chosen): the sky over the user's home city.
    public var home: PlaceCity?
    public var style: WidgetStyle
    /// `SkyPhotoLayer.smallWidgetScale` for systemSmall, 1 for systemMedium.
    public var photoScale: CGFloat

    public init(model: WidgetEntryModel, shape: SkyShape = .wide, home: PlaceCity? = nil, style: WidgetStyle = .standard,
                photoScale: CGFloat = 1) {
        self.model = model
        self.shape = shape
        self.home = home
        self.style = style
        self.photoScale = photoScale
    }

    /// The place photo on the hill (REQ-PLC-006); hidden in StandBy night mode, where the red
    /// rendering turns it into a murky blob (owner review 2026-12-11).
    public var photo: Data? { style == .night ? nil : model.place?.photo }

    public var body: some View {
        if let sky = model.frame?.sky ?? WidgetTimeline.backdropSky(at: model.date, home: home) {
            // The scrim keeps the white text at AA, the empty state's invitation included. Widget text
            // reaches about 70% down, so widgets keep the full card shade.
            SkyCanvas(sky: sky, shape: shape, ground: model.place?.city.skyGround ?? .default, scrim: .card)
                .overlay { if style == .night { Color.black.opacity(style.dimming) } }
                // Small, medium and StandBy only: lock-screen families never draw this background.
                .overlay { SkyPhotoLayer(photo: photo, scale: photoScale) }
        } else {
            Color.black
        }
    }
}

private struct SkyText: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(.white).lineLimit(1)
    }
}

/// Name and city top-left, temperature top-right (both home-screen families).
private struct HeaderView: View {
    let content: WidgetContent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: content.name).font(.system(size: 16, weight: .bold))
                Text(verbatim: content.city).font(.system(size: 13)).opacity(0.92)
            }
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if let temp = content.temperature {
                Text(verbatim: temp).font(.system(size: 20)).monospacedDigit()
            }
        }
        .modifier(SkyText())
    }
}

private struct BigTime: View {
    let time: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: time)
            .font(.system(size: size, weight: .light))
            .monospacedDigit()
            .modifier(SkyText())
            .minimumScaleFactor(0.7)
    }
}

/// Empty home-screen families: the invitation at the bottom-left, over the darker end of the scrim.
private struct EmptyMessage: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(3)
            .minimumScaleFactor(0.8)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
    }
}

/// systemSmall: name, city, temperature, big time over the sky.
public struct SmallWidgetView: View {
    public var content: WidgetContent

    public init(content: WidgetContent) { self.content = content }

    public var body: some View {
        if content.model.place == nil {
            EmptyMessage(text: content.emptyText, size: 15)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HeaderView(content: content)
                BigTime(time: content.time, size: 40).padding(.top, 6)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: content.accessibilityLabel))
        }
    }
}

/// systemMedium: name, city, temperature, big time and one status line.
public struct MediumWidgetView: View {
    public var content: WidgetContent

    public init(content: WidgetContent) { self.content = content }

    public var body: some View {
        if content.model.place == nil {
            EmptyMessage(text: content.emptyText, size: 17)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HeaderView(content: content)
                BigTime(time: content.time, size: 44).padding(.top, 4)
                if let status = content.statusLine {
                    Text(verbatim: status)
                        .font(.system(size: 15, weight: .semibold))
                        .modifier(SkyText())
                        .padding(.top, 6)
                        // Leave the photo window on the hill free.
                        .padding(.trailing, content.model.place?.photo == nil ? 0 : SkyPhotoLayer.textReserve)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: content.accessibilityLabel))
        }
    }
}

/// accessoryRectangular without a picture of its own: an icon and one short line of copy
/// (locked: "Unlock in A Sky Away", empty: "Add someone in A Sky Away").
private struct RectangularNotice: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
    }
}

/// accessoryCircular has no room for the copy: the icon alone, with the copy as its label.
private struct CircularNotice: View {
    let symbol: String
    let text: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
    }
}

/// accessoryRectangular: "Mama · Cebu" over the time and temperature, then the weather summary.
public struct RectangularWidgetView: View {
    public var content: WidgetContent

    public init(content: WidgetContent) { self.content = content }

    public var body: some View {
        if !content.model.premium {
            RectangularNotice(symbol: "lock.fill", text: content.lockedText)
        } else if content.model.place == nil {
            RectangularNotice(symbol: "person.crop.circle.badge.plus", text: content.emptyText)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(content.name) · \(content.city)")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(verbatim: content.time)
                        .font(.system(size: 26, weight: .regular))
                        .monospacedDigit()
                    if let temp = content.temperature {
                        Text(verbatim: temp).font(.system(size: 14, weight: .medium)).monospacedDigit()
                    }
                }
                .lineLimit(1)
                if let summary = content.summary {
                    Text(verbatim: summary).font(.system(size: 12)).lineLimit(1).opacity(0.85)
                }
            }
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: content.accessibilityLabel))
        }
    }
}

/// accessoryCircular: the name over the time.
public struct CircularWidgetView: View {
    public var content: WidgetContent

    public init(content: WidgetContent) { self.content = content }

    public var body: some View {
        if !content.model.premium {
            CircularNotice(symbol: "lock.fill", text: content.lockedText)
        } else if content.model.place == nil {
            CircularNotice(symbol: "person.crop.circle.badge.plus", text: content.emptyText)
        } else {
            VStack(spacing: 0) {
                Text(verbatim: content.name).font(.system(size: 12, weight: .semibold))
                Text(verbatim: content.time).font(.system(size: 17, weight: .medium)).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: content.accessibilityLabel))
        }
    }
}
