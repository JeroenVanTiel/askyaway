import SwiftUI
import MeanwhileKit

/// Their day (UI example 3): the place's sky card, the next 24 hours as a daylight band with your
/// shared waking hours below it, four forecast tiles and the coming-up list. Renders from cache.
struct TheirDayScreen: View {
    @Environment(AppModel.self) private var model
    var placeID: UUID
    var fixedNow: Date?

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let place = model.place(id: placeID) {
                TheirDayView(day: TheirDayModel.make(
                    name: place.name, city: place.city, file: model.file(for: place), now: fixedNow ?? context.date,
                    unit: model.temperatureUnit, homeTimeZone: model.homeTimeZone, homeHours: model.homeHours,
                    placeHours: model.hours(for: place)))
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The scrolling screen body for a computed model.
struct TheirDayView: View {
    var day: TheirDayModel
    var animated = true

    var body: some View {
        ScrollView {
            TheirDayContent(day: day, animated: animated)
        }
    }
}

/// The content without the scroll view (snapshot tests render this; ImageRenderer cannot draw a
/// ScrollView).
struct TheirDayContent: View {
    var day: TheirDayModel
    var animated = true

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            TheirDayHeader(day: day, animated: animated)
            if let title = Copy.optional(Copy.Keys.next24Hours) {
                Text(verbatim: title).font(.title2.bold()).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            DaylightCard(day: day)
            ForecastTilesRow(tiles: day.tiles)
            SuppressedMomentsSlot()
            if !day.comingUp.isEmpty {
                ComingUpList(title: day.comingUpTitle, rows: day.comingUp)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 16)
    }
}

/// Wide sky card with text over the sky, as the web SkyCard: name, city and country, the big local
/// time, then "weekday · temperature · weather" along the bottom.
struct TheirDayHeader: View {
    var day: TheirDayModel
    var animated: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 84

    var body: some View {
        MinimumAspectLayout(ratio: 5.0 / 3.0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: day.name)
                    .font(.title.bold())
                    .lineLimit(2)
                Text(verbatim: day.cityLine)
                    .font(.body)
                    .lineLimit(2)
                Text(verbatim: day.time)
                    .font(.system(size: timeSize, weight: .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.top, 4)
                Spacer(minLength: 8)
                Text(verbatim: day.bottomLine)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Theme.onSky)
            .shadow(color: Theme.skyTextShadow, radius: 6)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .frame(maxWidth: .infinity)
        .background {
            if animated {
                AnimatedSky(sky: day.sky, shape: .wide, scrim: true)
            } else {
                SkyCanvas(sky: day.sky, shape: .wide, scrim: true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: day.headerAccessibilityLabel))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("theirday.header")
    }
}

/// Their 24 hours (night, twilight, day) over your waking overlap, with the call window line.
struct DaylightCard: View {
    var day: TheirDayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TickLabels(ticks: day.ticks, label: \.placeLabel)
            DaylightBar(band: day.band)
                .frame(height: 36)
            sunLine
            if let caption = day.theirTimeCaption {
                Text(verbatim: caption).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            CallWindowBar(span: day.callWindowSpan)
                .frame(height: 36)
                .padding(.top, 8)
            TickLabels(ticks: day.ticks, label: \.homeLabel)
            if let caption = day.yourTimeCaption {
                Text(verbatim: caption).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            callLine
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).strokeBorder(Theme.hairline)
        }
    }

    /// Sunrise and sunset times with their symbols (the symbols carry the spoken words).
    @ViewBuilder private var sunLine: some View {
        if day.theirTimeCaption == nil, day.sunrise != nil || day.sunset != nil {
            HStack(spacing: 20) {
                if let sunrise = day.sunrise {
                    Label { Text(verbatim: sunrise).monospacedDigit() } icon: { Image(systemName: "sunrise.fill") }
                        .accessibilityIdentifier("theirday.sunrise")
                }
                if let sunset = day.sunset {
                    Label { Text(verbatim: sunset).monospacedDigit() } icon: { Image(systemName: "sunset.fill") }
                        .accessibilityIdentifier("theirday.sunset")
                }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.inkSecondary)
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    @ViewBuilder private var callLine: some View {
        switch day.callLine {
        case .sentence(let text):
            Text(verbatim: text).font(.headline).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("theirday.callwindow")
        case .titled(let title, let detail):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.headline)
                Text(verbatim: detail).font(.headline).monospacedDigit()
            }
            .foregroundStyle(Theme.ink)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("theirday.callwindow")
        case .none:
            EmptyView()
        }
    }
}

struct TickLabels: View {
    var ticks: [TheirDayModel.Tick]
    var label: KeyPath<TheirDayModel.Tick, String>

    var body: some View {
        GeometryReader { geo in
            ForEach(ticks, id: \.fraction) { tick in
                Text(verbatim: tick[keyPath: label])
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize()
                    .position(x: min(max(tick.fraction * geo.size.width, 24), geo.size.width - 24),
                              y: geo.size.height / 2)
            }
        }
        .frame(height: 22)
        // Four labels share one line: cap their size so they never collide (the times are also
        // in the call-window line and the tiles, which do scale).
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .environment(\.layoutDirection, .leftToRight) // a time axis runs left to right in every locale
        .accessibilityHidden(true)
    }
}

/// Night and day segments with soft twilight edges at sunrise and sunset.
struct DaylightBar: View {
    var band: DaylightBand

    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var stops: [Gradient.Stop] {
        let edge = 0.02
        var stops: [Gradient.Stop] = []
        for (i, segment) in band.segments.enumerated() {
            let a = band.fraction(segment.start), b = band.fraction(segment.end)
            let colour = segment.isDay ? Theme.bandDay : Theme.bandNight
            stops.append(.init(color: colour, location: i == 0 ? a : min(b, a + edge)))
            stops.append(.init(color: colour, location: i == band.segments.count - 1 ? b : max(a, b - edge)))
            if i < band.segments.count - 1 {
                stops.append(.init(color: Theme.bandTwilight, location: b))
            }
        }
        return stops
    }
}

/// Your 24 hours with the shared waking hours highlighted.
struct CallWindowBar: View {
    var span: ClosedRange<Double>?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                if let span {
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: max(geo.size.height, (span.upperBound - span.lowerBound) * geo.size.width))
                        .offset(x: span.lowerBound * geo.size.width)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

struct ForecastTilesRow: View {
    var tiles: [TheirDayModel.Tile]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let perRow = typeSize.isAccessibilitySize ? 2 : 4
        let rows = stride(from: 0, to: tiles.count, by: perRow).map { Array(tiles[$0..<min($0 + perRow, tiles.count)]) }
        // Tiles are a time sequence like the bars: left to right in every locale.
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(rows, id: \.first?.id) { row in
                GridRow {
                    ForEach(row) { tile in
                        cell(tile)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func cell(_ tile: TheirDayModel.Tile) -> some View {
        VStack(spacing: 8) {
            Text(verbatim: tile.time).font(.subheadline).monospacedDigit().foregroundStyle(Theme.inkSecondary)
            SkyCanvas(sky: tile.sky, shape: .tall)
                .frame(width: 44, height: 44)
                .clipShape(Circle())
            if let temperature = tile.temperature {
                Text(verbatim: temperature).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.ink)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tile.accessibilityLabel))
        .accessibilityIdentifier("theirday.tile")
    }
}

/// Lines about moments that were not notified (quiet hours, dedupe). Filled in S11.
struct SuppressedMomentsSlot: View {
    var body: some View { EmptyView() }
}

struct ComingUpList: View {
    var title: String
    var rows: [TheirDayModel.DayRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(.title2.bold()).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().overlay(Theme.hairline) }
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
                    layout {
                        Text(verbatim: row.dayLabel)
                            .font(.body)
                            .foregroundStyle(Theme.inkSecondary)
                            .frame(width: typeSize.isAccessibilitySize ? nil : 96, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: row.name).font(.headline).foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            if let kind = row.kind {
                                Text(verbatim: kind).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).strokeBorder(Theme.hairline) }
        }
    }
}
