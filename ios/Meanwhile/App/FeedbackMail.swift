import Foundation
import UIKit
import MeanwhileKit

/// "Send feedback" (REQ-SET-001): a mail draft to the support address with the app version and the
/// iOS version in the body. Nothing else is attached: no places, names, cities or identifiers.
enum FeedbackMail {
    static func url(to address: String = AppConfig.supportEmail,
                    appVersion: String = FeedbackMail.appVersion,
                    systemVersion: String = UIDevice.current.systemVersion) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [
            URLQueryItem(name: "subject", value: Copy.text("set.feedback_subject")),
            URLQueryItem(name: "body", value: "\n\n\u{2014}\n\(L10n.string("web.brand")) \(appVersion)\niOS \(systemVersion)"),
        ]
        return parts.url
    }

    /// "0.1.0 (1)" from the bundle.
    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    /// Hidden on devices that cannot open mail links (no Mail account, Mail removed).
    @MainActor
    static var canSend: Bool {
        UIApplication.shared.canOpenURL(URL(string: "mailto:")!)
    }
}
