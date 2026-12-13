import Foundation
import Observation
import StoreKit
import SkyAwayCore

/// The M3 check-in (T085): two anonymous one-tap questions, on day 7 and on day 30 after the first
/// launch, in test builds only (TestFlight, and Debug with `-checkIn`), never in App Store builds.
/// Nothing is sent unless the user taps an answer (that is the opt-in); each tap is one POST to
/// `<dataBaseURL>/v1/checkin/<round>/<question>/<answer>` with no body, no identifiers and no headers
/// of ours. The data worker only counts it.
@MainActor
@Observable
final class CheckIn {
    enum Round: String, CaseIterable { case day7, day30 }
    enum Question: String { case widget, card }
    enum Answer: String { case yes, no }
    enum Step: Equatable { case question(Question), thanks }

    /// The round on screen; nil hides the card.
    private(set) var round: Round?
    private(set) var step: Step = .question(.widget)

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let http: HTTPClient?
    @ObservationIgnored private let baseURL: URL
    @ObservationIgnored private var eligible = false
    /// Injected in tests.
    @ObservationIgnored var clock: () -> Date = { Date() }
    @ObservationIgnored var thanksDuration: Duration = .seconds(2)
    /// The answers in flight, so tests can wait for them.
    @ObservationIgnored private(set) var sending: [Task<Void, Never>] = []

    nonisolated static let firstLaunchKey = "checkin.first_launch"
    nonisolated static func doneKey(_ round: Round) -> String { "checkin.done.\(round.rawValue)" }

    init(defaults: UserDefaults, http: HTTPClient?, baseURL: URL = AppConfig.dataBaseURL) {
        self.defaults = defaults
        self.http = http
        self.baseURL = baseURL
    }

    /// A check-in that never shows and never records anything (previews, tests).
    static func inactive() -> CheckIn { CheckIn(defaults: UserDefaults(), http: nil) }

    /// At launch: remembers the first launch in every build (so the days count from install) and shows
    /// a due round when this build may ask.
    func start(eligible: Bool) {
        if defaults.object(forKey: Self.firstLaunchKey) == nil { defaults.set(clock(), forKey: Self.firstLaunchKey) }
        self.eligible = eligible
        refresh()
    }

    /// When the app comes back to the foreground (it may stay alive across day 7).
    func refresh() {
        guard eligible, round == nil, let first = defaults.object(forKey: Self.firstLaunchKey) as? Date else { return }
        round = Self.dueRound(firstLaunch: first, now: clock(), done: doneRounds)
        step = .question(.widget)
    }

    var doneRounds: Set<Round> { Set(Round.allCases.filter { defaults.bool(forKey: Self.doneKey($0)) }) }

    /// Day 7 is due from day 7 and day 30 from day 30, each once. From day 30 only day 30 is asked,
    /// also when day 7 was never answered.
    nonisolated static func dueRound(firstLaunch: Date, now: Date, done: Set<Round>) -> Round? {
        let days = Int((now.timeIntervalSince(firstLaunch) / 86_400).rounded(.down))
        if days >= 30 { return done.contains(.day30) ? nil : .day30 }
        if days >= 7 { return done.contains(.day7) ? nil : .day7 }
        return nil
    }

    /// Test builds only: the TestFlight (sandbox) environment, or Debug with `-checkIn`.
    nonisolated static func isEligible(environment: AppStore.Environment?, debugLaunch: Bool) -> Bool {
        debugLaunch || environment == .sandbox
    }

    /// The App Store environment of this install, from the verified app transaction; nil when unknown.
    static func installEnvironment() async -> AppStore.Environment? {
        guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else { return nil }
        return transaction.environment
    }

    /// The request for one tap: POST, no body, no headers of ours.
    nonisolated static func request(baseURL: URL, round: Round, question: Question, answer: Answer) -> HTTPRequest {
        HTTPRequest(url: baseURL.appending(path: "v1/checkin/\(round.rawValue)/\(question.rawValue)/\(answer.rawValue)"),
                    method: "POST", headers: [:])
    }

    func answer(_ answer: Answer) {
        guard let round, case .question(let question) = step else { return }
        defaults.set(true, forKey: Self.doneKey(round))   // asked once, even if the app closes now
        send(Self.request(baseURL: baseURL, round: round, question: question, answer: answer))
        if question == .widget {
            step = .question(.card)
        } else {
            step = .thanks
            Task { [weak self] in
                try? await Task.sleep(for: self?.thanksDuration ?? .seconds(2))
                if self?.step == .thanks { self?.round = nil }
            }
        }
    }

    /// Ends the round without sending anything.
    func skip() {
        guard let round else { return }
        defaults.set(true, forKey: Self.doneKey(round))
        self.round = nil
    }

    private func send(_ request: HTTPRequest) {
        guard let http else { return }   // offline (placeholder host or seeded launches): nothing leaves the device
        sending.append(Task { _ = try? await http.send(request) })
    }
}
