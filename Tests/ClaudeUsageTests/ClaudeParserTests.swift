import MeltCore
import XCTest
@testable import ClaudeUsage

final class ClaudeParserTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_764_000_000)

    func testNormal() throws {
        let json = """
        {"five_hour": {"utilization": 38.0, "resets_at": "2026-12-03T08:00:00.123456+00:00"},
         "seven_day": {"utilization": 12, "resets_at": "2026-12-07T00:00:00Z"},
         "seven_day_opus": null, "extra_usage": {"is_enabled": false}}
        """
        let snapshot = try ClaudeProvider.parseUsage(Data(json.utf8), plan: "Max", fetchedAt: now)
        XCTAssertEqual(snapshot.session?.remainingPercent, 62)
        XCTAssertEqual(snapshot.weekly?.remainingPercent, 88)
        XCTAssertEqual(snapshot.weekly?.resetsAt, ISO8601.parse("2026-12-07T00:00:00Z"))
        XCTAssertNotNil(snapshot.session?.resetsAt)
        XCTAssertEqual(snapshot.plan, "Max")
    }

    func testFiveHourNullLeavesSessionEmpty() throws {
        let json = """
        {"five_hour": null, "seven_day": null,
         "seven_day_oauth_apps": {"utilization": 40, "resets_at": "2026-12-07T00:00:00Z"}}
        """
        let snapshot = try ClaudeProvider.parseUsage(Data(json.utf8), plan: nil, fetchedAt: now)
        XCTAssertNil(snapshot.session)
        XCTAssertEqual(snapshot.weekly?.remainingPercent, 60)
    }

    func testFreePlanBothNull() throws {
        let snapshot = try ClaudeProvider.parseUsage(Data(#"{"five_hour":null,"seven_day":null}"#.utf8), plan: nil, fetchedAt: now)
        XCTAssertNil(snapshot.session)
        XCTAssertNil(snapshot.weekly)
    }

    func testSixDigitFractionalSeconds() throws {
        let date = try XCTUnwrap(ISO8601.parse("2026-12-03T08:00:00.123456+00:00"))
        let expected = try XCTUnwrap(ISO8601.parse("2026-12-03T08:00:00Z"))
        XCTAssertEqual(date.timeIntervalSince1970, expected.timeIntervalSince1970, accuracy: 1)
    }

    func testCredentials() throws {
        let json = """
        {"claudeAiOauth": {"accessToken": "sk-ant-oat-x", "refreshToken": "r",
          "expiresAt": 1764720000000, "scopes": ["user:inference","user:profile"],
          "subscriptionType": "max", "rateLimitTier": "default_claude_max_20x"}}
        """
        let creds = try ClaudeCredentialParser.parse(Data(json.utf8))
        XCTAssertEqual(creds.expiresAt, Date(timeIntervalSince1970: 1_764_720_000))
        XCTAssertEqual(creds.scopes, ["user:inference", "user:profile"])
        XCTAssertEqual(ClaudeProvider.planName(creds), "Max 20x")
    }

    func testMcpOAuthOnlyRequiresRelogin() {
        let json = #"{"mcpOAuth": {"some-server": {"accessToken": "x"}}}"#
        XCTAssertThrowsError(try ClaudeCredentialParser.parse(Data(json.utf8))) { error in
            XCTAssertEqual(error as? UsageError, .claudeReloginRequired)
        }
    }

    func testKeychainHexPassword() {
        let json = #"{"a":1}"#
        let hex = json.utf8.map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(ClaudeKeychainCLICredentialSource.decodePassword(Data((hex + "\n").utf8)), Data(json.utf8))
        XCTAssertEqual(ClaudeKeychainCLICredentialSource.decodePassword(Data((json + "\n").utf8)), Data(json.utf8))
    }
}
