import MeltCore
import XCTest
@testable import CodexUsage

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
            XCTAssertEqual(error as? UsageError, .codexApiKeyLogin)
        }
    }

    func testCodexAuthReadsExp() throws {
        let payload = Data(#"{"exp":1700000000}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        let json = #"{"OPENAI_API_KEY": null, "tokens": {"access_token": "h.\#(payload).s", "account_id": "acc"}}"#
        let creds = try CodexAuth.parse(Data(json.utf8))
        XCTAssertEqual(creds.expiresAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(creds.accountID, "acc")
    }
}
