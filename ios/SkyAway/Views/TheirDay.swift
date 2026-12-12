import SwiftUI
import UIKit
import SkyAwayKit

/// Their day (UI example 3): the place's sky card, the next 24 hours as a daylight band with your
/// shared waking hours below it, four forecast tiles and the coming-up list. Renders from cache.
struct TheirDayScreen: View {
    @Environment(AppModel.self) private var model
    var placeID: UUID
    var fixedNow: Date?

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let place = model.place(id: placeID) {
                let now = fixedNow ?? context.date
                TheirDayView(day: TheirDayModel.make(
                    name: place.name, city: place.city, file: model.file(for: place), now: now,
                    unit: model.temperatureUnit, homeTimeZone: model.homeTimeZone, homeHours: model.homeHours,
                    placeHours: model.hours(for: place)).with(photo: place.photo),
                    quietMoments: model.quietMoments(for: place, now: now),
                    contact: CallContact(number: place.callNumber, onLink: {
                        ContactPicker.present { try? model.setCallNumber($0, for: place) }
                    })) { momentId in
                    model.presentedCard = CardRef(placeId: place.id, momentId: momentId)
                }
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
    var quietMoments: [QuietMoment] = []
    var contact: CallContact? = nil
    var onOpenMoment: (String) -> Void = { _ in }

    var body: some View {
        ScrollView {
            TheirDayContent(day: day, animated: animated, quietMoments: quietMoments, contact: contact,
                            onOpenMoment: onOpenMoment)
        }
    }
}

/// The content without the scroll view (snapshot tests render this; ImageRenderer cannot draw a
/// ScrollView).
struct TheirDayContent: View {
    var day: TheirDayModel
    var animated = true
    var quietMoments: [QuietMoment] = []
    var contact: CallContact? = nil
    var onOpenMoment: (String) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            TheirDayHeader(day: day, animated: animated)
            if let title = Copy.optional(Copy.Keys.next24Hours) {
                Text(verbatim: title).font(.title2.bold()).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            DaylightCard(day: day, contact: contact, interactive: animated)
            ForecastTilesRow(tiles: day.tiles, ground: day.ground)
            SuppressedMomentsSlot(moments: quietMoments, onOpen: onOpenMoment)
            if !day.comingUp.isEmpty {
                ComingUpList(title: day.comingUpTitle, rows: day.comingUp)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 16)
    }
}

/// Wide sky card with text over the sky, as the web SkyCard: name with city and country top left, the
/// big local time top right, then "weekday · temperature · weather" along the bottom. The card is 3:2
/// so the clock and a two-line city clear the cloud band. At accessibility text sizes the clock moves
/// under the name and city.
struct TheirDayHeader: View {
    var day: TheirDayModel
    var animated: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 84
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the card is taller (0.6) and the clock sits below the bottom line, on
        // the ground: it keeps the clock clear of the clouds at large text sizes (owner decision 2026-12-12).
        MinimumAspectLayout(ratio: typeSize.isAccessibilitySize ? 0.6 : 3.0 / 2.0) {
            VStack(alignment: .leading, spacing: 2) {
                if typeSize.isAccessibilitySize {
                    nameAndCity
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        // Room for the name and a two-line city: the clock scales down instead of
                        // squeezing them (an 84 pt clock alone left "Mam / a" on a phone).
                        nameAndCity.frame(minWidth: 128, maxWidth: .infinity, alignment: .leading)
                        clock.layoutPriority(1)
                    }
                }
                Spacer(minLength: 8)
                Text(verbatim: day.bottomLine)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    // Leave the photo window on the hill free.
                    .padding(.trailing, photoReserve)
                if typeSize.isAccessibilitySize {
                    clock.padding(.top, 4).padding(.trailing, photoReserve)
                }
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
                AnimatedSky(sky: day.sky, shape: .wide, ground: day.ground, scrim: true)
            } else {
                SkyCanvas(sky: day.sky, shape: .wide, ground: day.ground, scrim: true)
            }
            // A high sun or moon behind the name or clock: darken the top so the text stays readable.
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.38),
                                   .init(color: .black.opacity(0), location: 0.62)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(0.34 * SkyScene.highBodyShade(SkyView(day.sky), art: .shared, shape: .wide))
            SkyPhotoLayer(photo: day.photo)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: day.headerAccessibilityLabel))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("theirday.header")
    }

    private var photoReserve: CGFloat { day.photo == nil ? 0 : SkyPhotoLayer.textReserve }

    private var nameAndCity: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: day.name)
                .font(.title.bold())
                .lineLimit(2)
            Text(verbatim: day.cityLine)
                .font(.body)
                .lineLimit(2)
        }
    }

    private var clock: some View {
        Text(verbatim: day.time)
            .font(.system(size: timeSize, weight: .regular))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }
}

/// A sideways pan over a bar, reported as the finger's x in the view. Only begins when the drag starts
/// mostly horizontal, so the scroll view keeps up/down drags that start on a bar.
private struct SidewaysPan: UIViewRepresentable {
    var onChange: (CGFloat) -> Void
    var onEnd: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: SidewaysPan
        init(parent: SidewaysPan) { self.parent = parent }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            switch recognizer.state {
            case .began, .changed: parent.onChange(recognizer.location(in: recognizer.view).x)
            default: parent.onEnd()
            }
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

/// Their 24 hours (night, twilight, day) over your waking overlap, with the call window line.
struct DaylightCard: View {
    var day: TheirDayModel
    var contact: CallContact? = nil
    /// False in still renders (snapshots): ImageRenderer cannot draw the UIKit pan view and a still
    /// needs no drag.
    var interactive = true
    /// The moment under the finger while dragging along the bars; nil snaps back to now.
    @State private var planned: Date?
    /// The moment VoiceOver has adjusted to (half-hour steps).
    @State private var spoken: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TickLabels(ticks: day.ticks, label: \.placeLabel)
            DaylightBar(band: day.band)
                .frame(height: 36)
                .overlay { planLayer }
            sunLine
            if let caption = day.theirTimeCaption {
                Text(verbatim: caption).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            CallWindowBar(span: day.callWindowSpan)
                .frame(height: 36)
                .overlay { planLayer }
                .padding(.top, 8)
            TickLabels(ticks: day.ticks, label: \.homeLabel)
            planRow
            if let caption = day.yourTimeCaption {
                Text(verbatim: caption).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            callLine
            if let contact {
                CallButtonsRow(number: contact.number, onLink: contact.onLink)
            }
            if let offset = day.offsetLine {
                Text(verbatim: offset).font(.subheadline).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("theirday.offset")
            }
        }
        .padding(20)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).strokeBorder(Theme.hairline)
        }
    }

    /// Drag target and marker on a bar. The marker sits on both bars at the same moment.
    @ViewBuilder private var planLayer: some View {
        if let planner = day.planner {
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    if interactive {
                        // A UIKit pan that only begins sideways: a drag that starts on a bar but goes up or down
                        // still scrolls the screen (a SwiftUI DragGesture here blocks the scroll view).
                        SidewaysPan(onChange: { x in
                            let date = planner.date(at: min(1, max(0, x / max(geo.size.width, 1))))
                            if date != planned { planned = date }
                        }, onEnd: {
                            withAnimation(.easeOut(duration: 0.25)) { planned = nil }
                        })
                    }
                    if let planned {
                        Capsule()
                            .fill(Color.white)
                            .frame(width: 4, height: geo.size.height + 8)
                            .shadow(color: .black.opacity(0.35), radius: 1.5)
                            .position(x: planner.fraction(of: planned) * geo.size.width, y: geo.size.height / 2)
                            .allowsHitTesting(false)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: planned)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
        }
    }

    /// "Drag along the bars to plan a call.", or the planned line while dragging. For VoiceOver this
    /// is "Plan a call", adjustable in half-hour steps.
    @ViewBuilder private var planRow: some View {
        if let planner = day.planner {
            Text(verbatim: planned.map(planner.line(at:)) ?? Copy.text("plan.hint"))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(planned == nil ? Theme.inkSecondary : Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: Copy.text("plan.label")))
                .accessibilityValue(Text(verbatim: planner.line(at: spoken ?? planner.date(at: 0))))
                .accessibilityAdjustableAction { direction in
                    let base = spoken ?? planner.date(at: 0)
                    switch direction {
                    case .increment: spoken = planner.clamp(base + TheirDayModel.CallPlanner.step)
                    case .decrement: spoken = planner.clamp(base - TheirDayModel.CallPlanner.step)
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("theirday.plan")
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
    var ground: SkyGround = .default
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
            SkyCanvas(sky: tile.sky, shape: .tall, ground: ground)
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

/// Moments that were not notified (rate limits, type switched off), one line each; tapping opens
/// the sky card (REQ-MOM-003, REQ-MOM-005).
struct SuppressedMomentsSlot: View {
    var moments: [QuietMoment]
    var onOpen: (String) -> Void

    var body: some View {
        if !moments.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let title = Copy.optional(Copy.Keys.quietMoments) {
                    Text(verbatim: title).font(.title2.bold()).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 0) {
                    ForEach(Array(moments.enumerated()), id: \.element.id) { index, moment in
                        if index > 0 { Divider().overlay(Theme.hairline) }
                        Button { onOpen(moment.momentId) } label: {
                            HStack(spacing: 12) {
                                Text(verbatim: moment.line).font(.headline).foregroundStyle(Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text(verbatim: moment.time).font(.body).monospacedDigit().foregroundStyle(Theme.inkSecondary)
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.inkSecondary)
                            }
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("theirday.quietMoment")
                    }
                }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous).fill(Theme.surface))
            }
        }
    }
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
