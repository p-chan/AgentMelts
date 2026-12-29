import MeltCore
import XCTest
@testable import CopilotUsage

final class CopilotParserTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_735_000_000)

    func testNormal() throws {
        let json = """
        {"copilot_plan": "enterprise",
         "quota_reset_date_utc": "2027-01-01T00:00:00.000Z",
         "quota_snapshots": {
           "chat": {"percent_remaining": 100.0, "unlimited": true},
           "completions": {"percent_remaining": 100.0, "unlimited": true},
           "premium_interactions": {"percent_remaining": 89.5, "unlimited": false, "entitlement": 100000}}}
        """
        let snapshot = try CopilotProvider.parseUsage(Data(json.utf8), fetchedAt: now)
        XCTAssertNil(snapshot.session)
        XCTAssertNil(snapshot.weekly)
        XCTAssertEqual(snapshot.monthly?.usedPercent, 10.5)
        XCTAssertEqual(snapshot.monthly?.resetsAt, Date(timeIntervalSince1970: 1_798_761_600))
        XCTAssertEqual(snapshot.plan, "Enterprise")
    }

    func testUnlimitedHasNoWindow() throws {
        let json = #"{"quota_snapshots": {"premium_interactions": {"percent_remaining": 100.0, "unlimited": true}}}"#
        XCTAssertNil(try CopilotProvider.parseUsage(Data(json.utf8), fetchedAt: now).monthly)
    }

    func testWithoutQuotaSnapshots() throws {
        let snapshot = try CopilotProvider.parseUsage(Data(#"{"copilot_plan": "individual"}"#.utf8), fetchedAt: now)
        XCTAssertNil(snapshot.monthly)
        XCTAssertEqual(snapshot.plan, "Individual")
    }

    func testDecodeGitHubCLIPassword() {
        let encoded = Data("gho_example".utf8).base64EncodedString()
        XCTAssertEqual(GitHubCLIAuth.decodePassword("go-keyring-base64:\(encoded)"), "gho_example")
        XCTAssertEqual(GitHubCLIAuth.decodePassword("gho_example"), "gho_example")
        XCTAssertNil(GitHubCLIAuth.decodePassword("go-keyring-base64:%%%"))
    }

    func testAccountIsLatestLogin() throws {
        let json = """
        // User settings belong in settings.json.
        // This file is managed automatically.
        {"lastLoggedInUser": {"host": "https://github.com", "login": "b"},
         "loggedInUsers": [{"host": "https://github.com", "login": "a", "kind": "githubDotCom"},
                           {"host": "https://github.com", "login": "b", "kind": "githubDotCom"}]}
        """
        XCTAssertEqual(try CopilotCLIAuth.parseAccount(Data(json.utf8)), .init(host: "https://github.com", login: "b"))
    }

    func testAccountIgnoresLoggedOutUser() throws {
        let json = """
        {"lastLoggedInUser": {"host": "https://github.com", "login": "b"},
         "loggedInUsers": [{"host": "https://github.com", "login": "a"}]}
        """
        XCTAssertEqual(try CopilotCLIAuth.parseAccount(Data(json.utf8))?.login, "a")
    }

    func testNoAccount() throws {
        XCTAssertNil(try CopilotCLIAuth.parseAccount(Data(#"{"firstLaunchAt": "2026-12-10T05:43:52.452Z"}"#.utf8)))
        XCTAssertNil(try CopilotCLIAuth.parseAccount(Data(#"{"loggedInUsers": []}"#.utf8)))
        XCTAssertThrowsError(try CopilotCLIAuth.parseAccount(Data("{".utf8)))
    }

    func testUnsupportedHost() async {
        do {
            _ = try await CopilotCLIAuth.loadToken(.init(host: "https://example.ghe.com", login: "a"))
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? UsageError, .copilotUnsupportedHost("https://example.ghe.com"))
        }
    }
}
