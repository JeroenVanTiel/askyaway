import SwiftUI
import UIKit
import SkyAwayKit

/// The linked number and what "Link a contact" does, passed down from the screen.
struct CallContact {
    var number: String?
    var onLink: () -> Void
}

/// Under the call line on Their day: Call, FaceTime and (when installed) WhatsApp for the linked
/// number, or a small "Link a contact" when there is none.
struct CallButtonsRow: View {
    var number: String?
    var onLink: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var hasWhatsApp = false

    var body: some View {
        Group {
            if let number, let links = CallLinks(number: number) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons(links) }
                    VStack(alignment: .leading, spacing: 8) { buttons(links) }
                }
                .buttonStyle(.bordered)
                .tint(Theme.accent)
                .task(id: number) {
                    hasWhatsApp = links.whatsApp.map { UIApplication.shared.canOpenURL($0) } ?? false
                }
            } else {
                Button(action: onLink) {
                    Label {
                        Text(verbatim: Copy.text("set.place.contact_link"))
                    } icon: {
                        Image(systemName: "person.crop.circle.badge.plus")
                    }
                }
                .buttonStyle(.borderless)
                .font(.subheadline)
                .tint(Theme.accent)
                .accessibilityIdentifier("theirday.contact.link")
            }
        }
    }

    @ViewBuilder private func buttons(_ links: CallLinks) -> some View {
        button("call.phone", symbol: "phone.fill", url: links.phone, id: "theirday.call.phone")
        button("call.facetime", symbol: "video.fill", url: links.faceTime, id: "theirday.call.facetime")
        if hasWhatsApp, let whatsApp = links.whatsApp {
            button("call.whatsapp", symbol: "message.fill", url: whatsApp, id: "theirday.call.whatsapp")
        }
    }

    private func button(_ key: String, symbol: String, url: URL, id: String) -> some View {
        Button {
            openURL(url)
        } label: {
            Label { Text(verbatim: Copy.text(key)) } icon: { Image(systemName: symbol) }
                .fixedSize()
        }
        .accessibilityIdentifier(id)
    }
}
