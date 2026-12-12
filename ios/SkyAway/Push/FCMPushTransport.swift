import Foundation
import os
import FirebaseCore
import FirebaseMessaging

/// The two Messaging calls the transport makes, as a seam: tests use a fake, so they need no Firebase
/// project and stay offline.
protocol TopicMessaging: AnyObject {
    func subscribe(toTopic topic: String) async throws
    func unsubscribe(fromTopic topic: String) async throws
}

extension Messaging: TopicMessaging {}

enum PushTopicError: Error, Equatable {
    /// Only topic names (city_<id>) may reach the transport (OQ-05).
    case notATopic(String)
    /// Firebase is not configured (yet, or not at all under tests).
    case notConfigured
}

/// FCM topics (S11). TopicSync only records the topics that succeed, so a call that fails before
/// Firebase is configured or before the APNs token arrives is retried when the FCM registration token
/// shows up (AppDelegate).
final class FCMPushTransport: PushTransport {
    private let log = Logger(subsystem: "app.askyaway.ios", category: "push")
    private let messaging: () -> TopicMessaging?

    init(messaging: @escaping () -> TopicMessaging? = { FirebaseApp.app() == nil ? nil : Messaging.messaging() }) {
        self.messaging = messaging
    }

    func subscribe(topic: String) async throws {
        let messaging = try ready(topic)
        do {
            try await messaging.subscribe(toTopic: topic)
            log.info("subscribed \(topic, privacy: .public)")
        } catch {
            log.error("subscribe \(topic, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    func unsubscribe(topic: String) async throws {
        let messaging = try ready(topic)
        do {
            try await messaging.unsubscribe(fromTopic: topic)
            log.info("unsubscribed \(topic, privacy: .public)")
        } catch {
            log.error("unsubscribe \(topic, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    private func ready(_ topic: String) throws -> TopicMessaging {
        guard Self.isTopic(topic) else { throw PushTopicError.notATopic(topic) }
        guard let messaging = messaging() else { throw PushTopicError.notConfigured }
        return messaging
    }

    /// city_ and a city id: letters, digits, '-' and '_' only (FCM's topic alphabet, no names).
    static func isTopic(_ topic: String) -> Bool {
        guard topic.hasPrefix("city_"), topic.count > 5 else { return false }
        return topic.dropFirst(5).allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}
