import Foundation

/// Deployment configuration. The data host is the pipeline worker (OQ-01, live 2026-12-12); the site is
/// web/ on Cloudflare Pages at askyaway.app (S12). Change them here only.
enum AppConfig {
    /// Place files live at `<dataBaseURL>/v1/places/<city_id>.json` (pipeline/wrangler.toml).
    static let dataBaseURL = URL(string: "https://data.askyaway.app")!
    /// The public site; a sky card links to `<siteBaseURL>/s/<city_id>` (REQ-MOM-005).
    static let siteBaseURL = URL(string: "https://askyaway.app")!
    static let privacyPolicyURL = URL(string: "https://askyaway.app/privacy")!
    /// Terms of Use on the paywall (App Store Review Guideline 3.1.2). Apple's standard EULA until the
    /// owner publishes their own terms.
    static let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// "Send feedback" drafts a mail to it; Cloudflare Email Routing forwards it to the owner.
    static let supportEmail = "support@askyaway.app"

    /// No requests are made while the data host is a placeholder: every screen renders from cache.
    static var networkEnabled: Bool { !(dataBaseURL.host ?? "").hasSuffix(".invalid") }
}
