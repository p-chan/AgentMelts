import XCTest
@testable import MeltCore

final class ConfigTests: XCTestCase {
    func testDefaultURLUsesXDGConfigHome() {
        let home = URL(fileURLWithPath: "/Users/me")
        XCTAssertEqual(
            ConfigFile.defaultURL(directory: "claudemelt", environment: ["XDG_CONFIG_HOME": "/tmp/xdg"], home: home).path,
            "/tmp/xdg/claudemelt/config.json"
        )
        XCTAssertEqual(ConfigFile.defaultURL(directory: "claudemelt", environment: [:], home: home).path, "/Users/me/.config/claudemelt/config.json")
        // Relative paths are ignored, per the XDG spec.
        XCTAssertEqual(
            ConfigFile.defaultURL(directory: "claudemelt", environment: ["XDG_CONFIG_HOME": "relative"], home: home).path,
            "/Users/me/.config/claudemelt/config.json"
        )
    }

    func testParseFallsBackToDefaults() {
        XCTAssertEqual(ConfigFile.parse(nil), MeltConfig())
        XCTAssertEqual(ConfigFile.parse(Data("not json".utf8)), MeltConfig())
        let invalid = #"{"refreshIntervalMinutes": 7, "language": "fr"}"#
        XCTAssertEqual(ConfigFile.parse(Data(invalid.utf8)), MeltConfig())
        // Non-finite numbers must not crash the conversion to Int.
        XCTAssertEqual(ConfigFile.parse(Data(#"{"refreshIntervalMinutes": "NaN"}"#.utf8)), MeltConfig())
        XCTAssertEqual(ConfigFile.parse(Data(#"{"refreshIntervalMinutes": "1e400"}"#.utf8)), MeltConfig())
        let valid = #"{"refreshIntervalMinutes": 5, "language": "ja"}"#
        XCTAssertEqual(ConfigFile.parse(Data(valid.utf8)), MeltConfig(refreshIntervalMinutes: 5, language: "ja"))
    }

    func testSaveKeepsUnknownKeys() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = ConfigFile(url: dir.appendingPathComponent("claudemelt/config.json"))
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"futureKey": true, "refreshIntervalMinutes": 1}"#.utf8).write(to: file.url)

        try file.save(MeltConfig(refreshIntervalMinutes: 10, language: "en"))

        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        XCTAssertEqual(root["futureKey"] as? Bool, true)
        XCTAssertEqual(file.load(), MeltConfig(refreshIntervalMinutes: 10, language: "en"))
    }

    func testWatcherNotifiesOnAtomicReplace() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = ConfigFile(url: dir.appendingPathComponent("config.json"))
        try file.save(MeltConfig())

        let changed = expectation(description: "changed")
        changed.assertForOverFulfill = false
        let watcher = ConfigWatcher(url: file.url) { changed.fulfill() }
        watcher.start()
        Thread.sleep(forTimeInterval: 0.2)
        // Replace the file atomically, as editors do.
        try Data(#"{"refreshIntervalMinutes": 5}"#.utf8).write(to: file.url, options: .atomic)
        wait(for: [changed], timeout: 3)
        withExtendedLifetime(watcher) {}
    }
}

