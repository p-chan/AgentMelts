import Foundation

/// Stores the latest snapshot. Switch to an App Group suiteName to support widgets.
/// Settings live in ConfigFile (~/.config/<app>/config.json).
public final class SnapshotStorage: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static func snapshot(_ id: ProviderID) -> String { "snapshot.\(id.rawValue)" }
    }

    public func snapshot(for id: ProviderID) -> UsageSnapshot? {
        guard let data = defaults.data(forKey: Key.snapshot(id)) else { return nil }
        return try? JSONDecoder().decode(UsageSnapshot.self, from: data)
    }

    public func save(_ snapshot: UsageSnapshot, for id: ProviderID) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Key.snapshot(id))
    }
}
