import XCTest
@testable import MeltCore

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
            XCTAssertEqual(error as? UsageError, .reloginRequired)
        }
    }

    func testKeychainHexPassword() {
        let json = #"{"a":1}"#
        let hex = json.utf8.map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(ClaudeKeychainCLICredentialSource.decodePassword(Data((hex + "\n").utf8)), Data(json.utf8))
        XCTAssertEqual(ClaudeKeychainCLICredentialSource.decodePassword(Data((json + "\n").utf8)), Data(json.utf8))
    }
}

final class CodexParserTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_735_000_000)

    func testNormal() throws {
        let json = """
        {"plan_type": "pro",
         "rate_limit": {
           "primary_window":   {"used_percent": 15, "reset_at": 1735401600, "limit_window_seconds": 18000},
           "secondary_window": {"used_percent": 5,  "reset_at": 1735920000, "limit_window_seconds": 604800}}}
        """
        let snapshot = try CodexProvider.parseUsage(Data(json.utf8), fetchedAt: now)
        XCTAssertEqual(snapshot.session?.remainingPercent, 85)
        XCTAssertEqual(snapshot.session?.resetsAt, Date(timeIntervalSince1970: 1_735_401_600))
        XCTAssertEqual(snapshot.weekly?.remainingPercent, 95)
        XCTAssertEqual(snapshot.weekly?.resetsAt, Date(timeIntervalSince1970: 1_735_920_000))
        XCTAssertEqual(snapshot.plan, "Pro")
    }

    func testPrimaryIsWeekly() throws {
        let json = """
        {"rate_limit": {
           "primary_window":   {"used_percent": 30, "reset_at": 1735920000, "limit_window_seconds": 604800},
           "secondary_window": {"used_percent": 10, "reset_at": 1735401600, "limit_window_seconds": 18000}}}
        """
        let snapshot = try CodexProvider.parseUsage(Data(json.utf8), fetchedAt: now)
        XCTAssertEqual(snapshot.session?.remainingPercent, 90)
        XCTAssertEqual(snapshot.weekly?.remainingPercent, 70)
    }

    func testOnlyWeeklyWindow() throws {
        let json = """
        {"rate_limit": {"primary_window": {"used_percent": 30, "reset_at": 1735920000, "limit_window_seconds": 604800},
                        "secondary_window": null}}
        """
        let snapshot = try CodexProvider.parseUsage(Data(json.utf8), fetchedAt: now)
        XCTAssertNil(snapshot.session)
        XCTAssertEqual(snapshot.weekly?.remainingPercent, 70)
    }

    func testWithoutWindowSecondsUsesPosition() throws {
        let json = """
        {"rate_limit": {"primary_window": {"used_percent": 1, "reset_at": 1},
                        "secondary_window": {"used_percent": 2, "reset_at": 2}}}
        """
        let snapshot = try CodexProvider.parseUsage(Data(json.utf8), fetchedAt: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 1)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 2)
    }

    func testApiKeyLogin() {
        let json = #"{"OPENAI_API_KEY": "sk-xxx", "tokens": null}"#
        XCTAssertThrowsError(try CodexAuth.parse(Data(json.utf8))) { error in
            XCTAssertEqual(error as? UsageError, .apiKeyLogin)
        }
    }
}

final class JWTTests: XCTestCase {
    func testExpiration() throws {
        // {"alg":"none"} . {"exp":1764720000,"sub":"a"} in base64url
        func b64url(_ s: String) -> String {
            Data(s.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let token = "\(b64url(#"{"alg":"none"}"#)).\(b64url(#"{"exp":1764720000,"sub":"a?"}"#)).sig"
        XCTAssertEqual(JWT.expiration(token), Date(timeIntervalSince1970: 1_764_720_000))
        XCTAssertNil(JWT.expiration("not-a-jwt"))
    }

    func testCodexAuthReadsExp() throws {
        let payload = Data(#"{"exp":1700000000}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        let json = #"{"OPENAI_API_KEY": null, "tokens": {"access_token": "h.\#(payload).s", "account_id": "acc"}}"#
        let creds = try CodexAuth.parse(Data(json.utf8))
        XCTAssertEqual(creds.expiresAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(creds.accountID, "acc")
    }
}

final class RetryAfterTests: XCTestCase {
    private func response(_ value: String) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://example.com")!, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": value])!
    }

    func testRetryAfterIsClamped() {
        XCTAssertEqual(HTTPClient.retryAfter(response("120")), 120)
        XCTAssertEqual(HTTPClient.retryAfter(response("9223372036854775808")), HTTPClient.maxRetryAfter)
        XCTAssertEqual(HTTPClient.retryAfter(response("-5")), 0)
        XCTAssertNil(HTTPClient.retryAfter(response("inf")))
    }
}
