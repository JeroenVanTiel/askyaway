import Foundation

/// Deployment configuration. The data host is the pipeline worker (OQ-01, live 2026-12-12); the site
/// links stay placeholders on the reserved .invalid TLD until the site is published. Change them here only.
enum AppConfig {
    /// Place files live at `<dataBaseURL>/v1/places/<city_id>.json` (pipeline/wrangler.toml).
    static let dataBaseURL = URL(string: "https://data.askyaway.app")!
    /// The public site; a sky card links to `<siteBaseURL>/s/<city_id>` (REQ-MOM-005).
    static let siteBaseURL = URL(string: "https://askyaway.example.invalid")!
    static let privacyPolicyURL = URL(string: "https://askyaway.example.invalid/privacy")!
    /// Terms of Use on the paywall (App Store Review Guideline 3.1.2). Apple's standard EULA until the
    /// owner publishes their own terms.
    static let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// PLACEHOLDER: the support address is not decided yet. "Send feedback" drafts a mail to it.
    static let supportEmail = "support@askyaway.example.invalid"

    /// No requests are made while the data host is a placeholder: every screen renders from cache.
    static var networkEnabled: Bool { !(dataBaseURL.host ?? "").hasSuffix(".invalid") }
}
