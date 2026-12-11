import Foundation
import SwiftData

/// CRUD and ordering for places. The shared store file lives in the app group so the widget can
/// list places; it is never synced (no CloudKit) and is backed up with the device (REQ-PLC-004).
@MainActor
public final class PlaceStore {
    public let container: ModelContainer
    public let context: ModelContext

    public init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
    }

    /// Local-only configuration: `cloudKitDatabase: .none` keeps places off every sync API.
    public static func configuration(url: URL) -> ModelConfiguration {
        ModelConfiguration(schema: Schema([Place.self]), url: url, allowsSave: true, cloudKitDatabase: .none)
    }

    /// - Parameters:
    ///   - inMemory: for tests and previews.
    ///   - url: store file; defaults to the app group's `AppGroup.placeStoreURL`.
    public static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema([Place.self])
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: [config])
        }
        let storeURL = url ?? AppGroup.placeStoreURL
        try FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        return try ModelContainer(for: schema, configurations: [configuration(url: storeURL)])
    }

    /// All places in display order.
    public func places() throws -> [Place] {
        try context.fetch(FetchDescriptor<Place>(sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)]))
    }

    @discardableResult
    public func add(name: String, city: PlaceCity, photo: Data? = nil, wakingWindow: WakingWindow? = nil,
                    now: Date = Date()) throws -> Place {
        let next = (try places().last?.order ?? -1) + 1
        let place = Place(name: name, city: city, photo: photo, wakingWindow: wakingWindow, order: next, createdAt: now)
        context.insert(place)
        try context.save()
        return place
    }

    public func save() throws {
        try context.save()
    }

    public func delete(_ place: Place) throws {
        let id = place.id
        context.delete(place)
        try renumber(try places().filter { $0.id != id })
    }

    /// Same semantics as SwiftUI's `onMove` / `Array.move(fromOffsets:toOffset:)`.
    public func move(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var list = try places()
        let moving = source.map { list[$0] }
        let before = source.filter { $0 < destination }.count
        for i in source.sorted(by: >) { list.remove(at: i) }
        list.insert(contentsOf: moving, at: destination - before)
        try renumber(list)
    }

    private func renumber(_ list: [Place]) throws {
        for (i, place) in list.enumerated() where place.order != i { place.order = i }
        try context.save()
    }
}
