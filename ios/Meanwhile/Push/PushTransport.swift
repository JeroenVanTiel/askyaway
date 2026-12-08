import Foundation
import os
import MeanwhileKit

/// The push transport behind a protocol (OQ-05): FCM topics today, an own APNs/FCM relay later.
/// Only topic names (city_<id>) ever reach it.
protocol PushTransport: AnyObject {
    func subscribe(topic: String) async throws
    func unsubscribe(topic: String) async throws
}

/// Stand-in until the FCM SDK and the owner's Firebase project are added (S11 blocked item): logs
/// the topic calls so the rest of the push path runs and is tested.
final class LoggingPushTransport: PushTransport {
    private let log = Logger(subsystem: "app.meanwhile.ios", category: "push")
    func subscribe(topic: String) async throws { log.info("subscribe \(topic, privacy: .public)") }
    func unsubscribe(topic: String) async throws { log.info("unsubscribe \(topic, privacy: .public)") }
}

/// Keeps the subscribed topics equal to the set of the places' cities: one topic per city, removed
/// when no place uses that city any more. Remembers what it subscribed across launches.
final class TopicSync {
    static let key = "push.topics"
    private let defaults: UserDefaults
    private let transport: PushTransport

    init(defaults: UserDefaults, transport: PushTransport) {
        self.defaults = defaults
        self.transport = transport
    }

    var subscribed: Set<String> { Set(defaults.stringArray(forKey: Self.key) ?? []) }

    func sync(cityIds: [String]) async {
        var current = subscribed
        var desired: [String] = []
        for id in cityIds where !desired.contains(PushPayload.topic(cityId: id)) {
            desired.append(PushPayload.topic(cityId: id))
        }
        for topic in desired where !current.contains(topic) {
            if (try? await transport.subscribe(topic: topic)) != nil { current.insert(topic) }
        }
        for topic in current.sorted() where !desired.contains(topic) {
            if (try? await transport.unsubscribe(topic: topic)) != nil { current.remove(topic) }
        }
        defaults.set(current.sorted(), forKey: Self.key)
    }
}
