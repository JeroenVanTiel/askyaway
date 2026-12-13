import SwiftUI
import SkyAwayKit

/// One place on the main screen (UI example 2): a wide sky with the big local time and the
/// temperature over it, then name and city, the status line and the call badge. The whole panel is
/// one accessibility element: "Name, City, HH:mm, N degrees, summary" (NFR-005).
struct SkyPanel: View {
    var model: SkyPanelModel
    /// Off for snapshots and widgets-like static frames; the sky also stops under reduced motion.
    var animated = true

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 48
    @ScaledMetric(relativeTo: .title) private var temperatureSize: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            skyBlock
            // The badge sits beside the text when every line fits there on one line; otherwise
            // (long Dutch badge, accessibility sizes) it moves below so the text keeps the full width.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) { textColumn; badge }
            } else {
                ViewThatFits(in: .horizontal) {
                    // Fixed size: beside the text the badge shows in full or not at all, never cut off.
                    HStack(alignment: .center, spacing: 12) { textColumn; badge.fixedSize() }
                    VStack(alignment: .leading, spacing: 12) { textColumn; badge }
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: model.accessibilityLabel))
        .accessibilityValue(Text(verbatim: badgeText))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("panel")
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(verbatim: model.name).fontWeight(.semibold).foregroundColor(Theme.ink)
                + Text(verbatim: " ")
                + Text(verbatim: model.city).foregroundColor(Theme.inkSecondary))
                .font(.title3)
                .singleLine()
            if !model.summary.isEmpty {
                Text(verbatim: model.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                    .singleLine()
            }
            if let stale = model.staleLabel {
                Text(verbatim: stale)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .singleLine()
                    .accessibilityIdentifier("panel.stale")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var badge: some View {
        if model.badge != .none {
            CallBadgeView(badge: model.badge)
        }
    }

    /// The badge is read as the panel's value, after the label.
    private var badgeText: String {
        model.badge.stringKey.map { Copy.text($0) } ?? ""
    }

    private var skyBlock: some View {
        ZStack(alignment: .topLeading) {
            // The panel keeps at least a 2:1 shape and grows with Dynamic Type.
            Color.clear.aspectRatio(2, contentMode: .fit)
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: model.time)
                    .font(.system(size: timeSize, weight: .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if let temperature = model.temperature {
                    Text(verbatim: temperature)
                        .font(.system(size: temperatureSize, weight: .regular))
                        .monospacedDigit()
                        .padding(.top, 6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .foregroundStyle(Theme.onSky)
            .shadow(color: Theme.skyTextShadow, radius: 6)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .background {
            if animated {
                AnimatedSky(sky: model.sky, shape: .wide, ground: model.ground, scrim: .top)
            } else {
                SkyCanvas(sky: model.sky, shape: .wide, ground: model.ground, scrim: .top)
            }
            SkyPhotoLayer(photo: model.photo)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.panelCorner, style: .continuous))
    }
}

/// "Good time to call" (filled), "Early there" / "Late there" (outlined), REQ-DAY-003.
struct CallBadgeView: View {
    var badge: CallBadge

    var body: some View {
        if let key = badge.stringKey {
            let good = badge == .goodTime
            Text(verbatim: Copy.text(key))
                .font(.subheadline.weight(good ? .semibold : .medium))
                .foregroundStyle(good ? Theme.onAccent : Theme.inkSecondary)
                .multilineTextAlignment(.center)
                .singleLine()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background {
                    Capsule().fill(good ? Theme.accent : Color.clear)
                }
                .overlay {
                    if !good { Capsule().strokeBorder(Theme.outline, lineWidth: 1.5) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("badge.\(badge.rawValue)")
        }
    }
}
