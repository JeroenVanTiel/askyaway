import XCTest
import SwiftUI
import StoreKit
@testable import SkyAway
import SkyAwayCore
import SkyAwayKit

/// The M3 check-in (T085): due by date, once per round, the exact anonymous request, nothing sent
/// without a tap, and never in App Store builds.
@MainActor
final class CheckInTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let base = URL(string: "https://data.askyaway.app")!

    private final class RecordingHTTP: HTTPClient, @unchecked Sendable {
        var requests: [HTTPRequest] = []
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            requests.append(request)
            return HTTPResponse(status: 204, body: Data())
        }
    }

    private func freshDefaults() -> UserDefaults {
        let name = "checkin-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    /// A check-in whose first launch was `daysAgo` days before "now".
    private func checkIn(daysAgo: Double, defaults: UserDefaults? = nil, http: HTTPClient? = nil) -> CheckIn {
        let defaults = defaults ?? freshDefaults()
        let checkIn = CheckIn(defaults: defaults, http: http, baseURL: base)
        checkIn.clock = { [start] in start }
        checkIn.start(eligible: true)   // records the first launch at `start`
        checkIn.clock = { [start, day] in start.addingTimeInterval(daysAgo * day) }
        checkIn.refresh()
        return checkIn
    }

    private func settle(_ checkIn: CheckIn) async {
        for task in checkIn.sending { await task.value }
    }

    // MARK: Due by date

    func testDueRoundByDate() {
        let due = { (days: Double, done: Set<CheckIn.Round>) in
            CheckIn.dueRound(firstLaunch: self.start, now: self.start.addingTimeInterval(days * self.day), done: done)
        }
        XCTAssertNil(due(0, []))
        XCTAssertNil(due(6.99, []), "not before day 7")
        XCTAssertEqual(due(7, []), .day7)
        XCTAssertEqual(due(29.9, []), .day7, "day 7 stays due until answered")
        XCTAssertNil(due(10, [.day7]))
        XCTAssertNil(due(29.9, [.day7]), "day 30 only from day 30")
        XCTAssertEqual(due(30, [.day7]), .day30)
        XCTAssertEqual(due(30, []), .day30, "day 7 never answered: only day 30 is asked")
        XCTAssertNil(due(45, [.day30]), "day 7 is not asked late once day 30 is done")
        XCTAssertNil(due(400, [.day7, .day30]))
    }

    func testFirstLaunchIsRecordedOnceAndInEveryBuild() {
        let defaults = freshDefaults()
        let first = CheckIn(defaults: defaults, http: nil, baseURL: base)
        first.clock = { [start] in start }
        first.start(eligible: false)   // an App Store build still remembers the first launch
        XCTAssertEqual(defaults.object(forKey: CheckIn.firstLaunchKey) as? Date, start)
        XCTAssertNil(first.round)

        let later = CheckIn(defaults: defaults, http: nil, baseURL: base)
        later.clock = { [start, day] in start.addingTimeInterval(8 * day) }
        later.start(eligible: true)
        XCTAssertEqual(defaults.object(forKey: CheckIn.firstLaunchKey) as? Date, start, "not moved by later launches")
        XCTAssertEqual(later.round, .day7)
    }

    // MARK: Once per round

    func testEachRoundIsAskedOnce() async {
        let defaults = freshDefaults()
        let http = RecordingHTTP()
        let first = checkIn(daysAgo: 8, defaults: defaults, http: http)
        XCTAssertEqual(first.round, .day7)
        XCTAssertEqual(first.step, .question(.widget))
        first.answer(.yes)
        XCTAssertEqual(first.step, .question(.card))
        first.answer(.no)
        XCTAssertEqual(first.step, .thanks)
        await settle(first)

        let again = CheckIn(defaults: defaults, http: http, baseURL: base)
        again.clock = { [start, day] in start.addingTimeInterval(9 * day) }
        again.start(eligible: true)
        XCTAssertNil(again.round, "day 7 was answered")

        again.clock = { [start, day] in start.addingTimeInterval(31 * day) }
        again.refresh()
        XCTAssertEqual(again.round, .day30)
    }

    func testAFirstAnswerCountsTheRoundAsAskedEvenIfTheAppClosesThen() {
        let defaults = freshDefaults()
        let first = checkIn(daysAgo: 8, defaults: defaults)
        first.answer(.yes)   // the widget question only; the app is closed before the card question
        XCTAssertEqual(first.doneRounds, [.day7])
        let next = checkIn(daysAgo: 9, defaults: defaults)
        XCTAssertNil(next.round)
    }

    func testThanksShowsBrieflyThenTheCardGoesAway() async throws {
        let checkIn = checkIn(daysAgo: 8)
        checkIn.thanksDuration = .milliseconds(50)
        checkIn.answer(.yes)
        checkIn.answer(.yes)
        XCTAssertEqual(checkIn.step, .thanks)
        XCTAssertNotNil(checkIn.round)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNil(checkIn.round)
    }

    // MARK: The request

    func testEachTapSendsOneBareAnonymousPost() async {
        let http = RecordingHTTP()
        let checkIn = checkIn(daysAgo: 8, http: http)
        checkIn.answer(.yes)
        checkIn.answer(.no)
        await settle(checkIn)
        // Each tap sends from its own task, so the two requests may arrive in either order.
        XCTAssertEqual(http.requests.sorted { $0.url.absoluteString > $1.url.absoluteString }, [
            HTTPRequest(url: URL(string: "https://data.askyaway.app/v1/checkin/day7/widget/yes")!, method: "POST", headers: [:]),
            HTTPRequest(url: URL(string: "https://data.askyaway.app/v1/checkin/day7/card/no")!, method: "POST", headers: [:]),
        ])
        XCTAssertNil(http.requests[0].url.query, "no query string")
    }

    func testDay30UsesItsOwnPath() {
        XCTAssertEqual(CheckIn.request(baseURL: base, round: .day30, question: .card, answer: .yes).url.absoluteString,
                       "https://data.askyaway.app/v1/checkin/day30/card/yes")
    }

    func testNothingIsSentWithoutATap() async {
        let http = RecordingHTTP()
        let shown = checkIn(daysAgo: 8, http: http)
        XCTAssertEqual(shown.round, .day7)
        shown.refresh()
        await settle(shown)
        XCTAssertTrue(http.requests.isEmpty, "showing the card sends nothing")
        shown.skip()
        await settle(shown)
        XCTAssertTrue(http.requests.isEmpty, "Skip sends nothing")
        XCTAssertNil(shown.round)
        XCTAssertEqual(shown.doneRounds, [.day7], "Skip ends the round")
    }

    func testOfflineSendsNothingAndStillMovesOn() async {
        let checkIn = checkIn(daysAgo: 8, http: nil)
        checkIn.answer(.yes)
        XCTAssertEqual(checkIn.step, .question(.card))
        XCTAssertTrue(checkIn.sending.isEmpty)
    }

    /// The real client: POST, no body, and none of our own headers.
    func testURLSessionClientSendsNoBody() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CaptureProtocol.self]
        CaptureProtocol.captured = nil
        let client = URLSessionHTTPClient(session: URLSession(configuration: config))
        let response = try await client.send(CheckIn.request(baseURL: base, round: .day7, question: .widget, answer: .yes))
        XCTAssertEqual(response.status, 204)
        let request = try XCTUnwrap(CaptureProtocol.captured)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://data.askyaway.app/v1/checkin/day7/widget/yes")
        XCTAssertNil(request.httpBody)
        XCTAssertNil(request.httpBodyStream)
        XCTAssertNil(request.value(forHTTPHeaderField: "Content-Type"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
    }

    // MARK: Test builds only

    func testOnlyTestBuildsMayAsk() {
        XCTAssertFalse(CheckIn.isEligible(environment: .production, debugLaunch: false), "App Store builds never ask")
        XCTAssertFalse(CheckIn.isEligible(environment: nil, debugLaunch: false))
        XCTAssertFalse(CheckIn.isEligible(environment: .xcode, debugLaunch: false))
        XCTAssertTrue(CheckIn.isEligible(environment: .sandbox, debugLaunch: false), "TestFlight")
        XCTAssertTrue(CheckIn.isEligible(environment: nil, debugLaunch: true), "Debug with -checkIn")
    }

    func testAnIneligibleBuildNeverShowsTheCard() {
        let defaults = freshDefaults()
        let checkIn = CheckIn(defaults: defaults, http: nil, baseURL: base)
        checkIn.clock = { [start] in start }
        checkIn.start(eligible: false)
        checkIn.clock = { [start, day] in start.addingTimeInterval(31 * day) }
        checkIn.refresh()
        XCTAssertNil(checkIn.round)
    }

    // MARK: Snapshots (en and nl, default and largest text)

    private func card(_ step: CheckIn.Question?) -> some View {
        let checkIn = checkIn(daysAgo: 8)
        if step == .card { checkIn.answer(.yes) }
        return CheckInCard(checkIn: checkIn)
            .padding(Theme.gutter)
            .frame(width: 390)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
    }

    private func snapshot(_ name: String, locale: String, step: CheckIn.Question = .widget, xxxl: Bool = false,
                          file: StaticString = #filePath, line: UInt = #line) {
        L10n.forcedLocale = locale
        defer { L10n.forcedLocale = nil }
        assertSnapshot(card(step), size: CGSize(width: 390, height: xxxl ? 640 : 270), named: name,
                       dynamicType: xxxl ? AccessibilityLayoutTests.xxxl : .large,
                       locale: Locale(identifier: locale), file: file, line: line)
    }

    func testCardSnapshotEnglish() { snapshot("checkin_en", locale: "en") }
    func testCardQuestionSnapshotEnglish() { snapshot("checkin_card_en", locale: "en", step: .card) }
    func testCardSnapshotDutch() { snapshot("checkin_nl", locale: "nl") }
    func testCardQuestionSnapshotDutch() { snapshot("checkin_card_nl", locale: "nl", step: .card) }
    func testCardSnapshotEnglishAtAccessibilityXXXL() { snapshot("checkin_en_xxxl", locale: "en", xxxl: true) }
    func testCardSnapshotDutchAtAccessibilityXXXL() { snapshot("checkin_nl_xxxl", locale: "nl", xxxl: true) }
}

/// Captures the request the real client sends and answers 204 with no body.
private final class CaptureProtocol: URLProtocol {
    nonisolated(unsafe) static var captured: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.captured = request
        let response = HTTPURLResponse(url: request.url!, statusCode: 204, httpVersion: "HTTP/1.1", headerFields: [:])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
