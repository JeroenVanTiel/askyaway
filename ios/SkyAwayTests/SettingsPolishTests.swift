// T115-T117 (REQ-PAY-001, REQ-SET-001, REQ-MOM-004): Terms of Use and privacy links on the paywall,
// the notifications-off state, and "Send feedback".
import XCTest
@testable import SkyAway
import SkyAwayKit

@MainActor
final class SettingsPolishTests: XCTestCase {
    private func model(status: NotificationAuthorization) throws -> (AppModel, InMemoryNotificationCenter) {
        let center = InMemoryNotificationCenter(status: status)
        let model = AppModel(store: PlaceStore(container: try PlaceStore.makeContainer(inMemory: true)),
                             settings: AppSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!),
                             cache: PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                             http: nil, push: RecordingPushTransport(), notificationCenter: center)
        return (model, center)
    }

    // MARK: T116 notifications off

    func testDeniedPermissionShowsTheNotificationsOffState() async throws {
        let (model, center) = try model(status: .denied)
        XCTAssertFalse(model.notificationsDenied)
        await model.refreshNotificationStatus()
        XCTAssertTrue(model.notificationsDenied)
        XCTAssertEqual(center.requestCount, 0, "reading the status never prompts")
        XCTAssertEqual(L10n.string("set.notifications_off"), "Notifications are off for \(L10n.string("web.brand")).")
    }

    func testTheStatusIsReadAgainAfterTheUserTurnsThemOn() async throws {
        let (model, center) = try model(status: .denied)
        await model.refreshNotificationStatus()
        center.status = .authorized // changed in the system Settings, then back to the app
        await model.refreshNotificationStatus()
        XCTAssertFalse(model.notificationsDenied)
    }

    func testUndeterminedIsNotOff() async throws {
        let (model, center) = try model(status: .notDetermined)
        await model.refreshNotificationStatus()
        XCTAssertFalse(model.notificationsDenied)
        XCTAssertEqual(center.requestCount, 0)
    }

    // MARK: T117 send feedback

    func testFeedbackDraftsAMailWithOnlyTheVersions() throws {
        let url = try XCTUnwrap(FeedbackMail.url(to: "help@example.com", appVersion: "0.1.0 (7)", systemVersion: "27.2"))
        XCTAssertEqual(url.scheme, "mailto")
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.path, "help@example.com")
        let query = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(Set(query.keys), ["subject", "body"], "nothing else is attached")
        XCTAssertEqual(query["subject"], L10n.string("set.feedback_subject"))
        XCTAssertTrue(query["body"]!.contains("0.1.0 (7)"))
        XCTAssertTrue(query["body"]!.contains("iOS 27.2"))
    }

    func testTheSupportAddressIsAMarkedPlaceholder() {
        XCTAssertTrue(AppConfig.supportEmail.hasSuffix(".invalid"), "replace when the owner picks an address")
        XCTAssertEqual(FeedbackMail.url()?.scheme, "mailto")
    }

    func testTheAppMayAskWhetherMailLinksOpen() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        // mailto for the support mail, whatsapp for the Their day call buttons (only queried, never sent).
        XCTAssertEqual(info["LSApplicationQueriesSchemes"] as? [String], ["mailto", "whatsapp"])
    }

    // MARK: T115 paywall links

    func testPaywallLinksToTheTermsOfUseAndThePrivacyPolicy() {
        XCTAssertEqual(AppConfig.termsOfUseURL.absoluteString,
                       "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/",
                       "Apple's standard EULA until the owner has their own")
        XCTAssertTrue(L10n.has("pay.terms_of_use"))
        XCTAssertTrue(L10n.has("set.privacy"))
    }
}
