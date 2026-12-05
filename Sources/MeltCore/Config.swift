import Foundation

/// The contents of the config file (~/.config/<app>/config.json).
public struct MeltConfig: Equatable, Sendable {
    public static let allowedIntervals = [1, 2, 5, 10, 15, 30]
    public static let defaultInterval = 2
    /// "system" follows the system language.
    public static let allowedLanguages = ["system", "en", "ja"]

    public var refreshIntervalMinutes: Int
    public var language: String

    public init(refreshIntervalMinutes: Int = defaultInterval, language: String = "system") {
        self.refreshIntervalMinutes = refreshIntervalMinutes
        self.language = language
    }
}

/// Reads and writes the config file, located per the XDG Base Directory spec.
public final class ConfigFile: @unchecked Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// $XDG_CONFIG_HOME/<directory>/config.json, or ~/.config when unset (or relative).
    public static func defaultURL(
        directory: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let base: URL
        if let dir = environment["XDG_CONFIG_HOME"], dir.hasPrefix("/") {
            base = URL(fileURLWithPath: dir, isDirectory: true)
        } else {
            base = home.appendingPathComponent(".config", isDirectory: true)
        }
        return base.appendingPathComponent(directory, isDirectory: true).appendingPathComponent("config.json")
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Unreadable or unknown values fall back to defaults, so typos in a hand-edited file don't break the app.
    public func load() -> MeltConfig {
        Self.parse(try? Data(contentsOf: url))
    }

    public static func parse(_ data: Data?) -> MeltConfig {
        var config = MeltConfig()
        guard let data, let root = try? JSON.object(data) else { return config }
        if let interval = JSON.int(root["refreshIntervalMinutes"]), MeltConfig.allowedIntervals.contains(interval) {
            config.refreshIntervalMinutes = interval
        }
        if let language = root["language"] as? String, MeltConfig.allowedLanguages.contains(language) {
            config.language = language
        }
        return config
    }

    /// Updates known keys and keeps unknown ones.
    public func save(_ config: MeltConfig) throws {
        var root = (try? Data(contentsOf: url)).flatMap { try? JSON.object($0) } ?? [:]
        root["refreshIntervalMinutes"] = config.refreshIntervalMinutes
        root["language"] = config.language
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        // If the file is a symlink (e.g. from dotfiles), write to its target instead of replacing the link.
        let target = url.resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (data + Data("\n".utf8)).write(to: target, options: .atomic)
    }
}

/// Watches the config file for changes.
/// Editors often replace the file on save, so both the file and its directory are watched.
public final class ConfigWatcher: @unchecked Sendable {
    private let url: URL
    private let onChange: @Sendable () -> Void
    private let queue = DispatchQueue(label: "melt.config-watcher")
    private var directorySource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?

    public init(url: URL, onChange: @escaping @Sendable () -> Void) {
        self.url = url
        self.onChange = onChange
    }

    public func start() {
        queue.async {
            self.watchDirectory()
            self.watchFile()
        }
    }

    private func watchDirectory() {
        let directory = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: queue)
        source.setEventHandler { [weak self] in
            // The file may have been recreated, so watch it again.
            self?.watchFile()
            self?.notify()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        directorySource = source
    }

    private func watchFile() {
        fileSource?.cancel()
        fileSource = nil
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename], queue: queue
        )
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            if !source.data.isDisjoint(with: [.delete, .rename]) { self.watchFile() }
            self.notify()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        fileSource = source
    }

    /// A save fires several events in a burst; coalesce them into one.
    private func notify() {
        pending?.cancel()
        let item = DispatchWorkItem { [onChange] in onChange() }
        pending = item
        queue.asyncAfter(deadline: .now() + 0.2, execute: item)
    }
}
