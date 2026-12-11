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
            // At accessibility sizes the badge moves below the text so names are not squeezed.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    (Text(verbatim: model.name).fontWeight(.semibold).foregroundColor(Theme.ink)
                        + Text(verbatim: " ")
                        + Text(verbatim: model.city).foregroundColor(Theme.inkSecondary))
                        .font(.title3)
                    if !model.summary.isEmpty {
                        Text(verbatim: model.summary)
                            .font(.body)
                            .foregroundStyle(Theme.inkSecondary)
                    }
                    if let stale = model.staleLabel {
                        Text(verbatim: stale)
                            .font(.footnote)
                            .foregroundStyle(Theme.inkSecondary)
                            .accessibilityIdentifier("panel.stale")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if model.badge != .none {
                    CallBadgeView(badge: model.badge)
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
                .font(.callout.weight(good ? .semibold : .medium))
                .foregroundStyle(good ? Theme.onAccent : Theme.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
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
