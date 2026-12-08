import Foundation
import MeltCore

extension Bundle {
    /// CodexUsage's resources. See `Bundle.appResources(target:)`.
    static let resources = Bundle.appResources(target: "CodexUsage") ?? .module
}

/// Looks up a string in this module's translations.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = NSLocalizedString(key, bundle: .resources, comment: "")
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

extension UsageError {
    static var codexApiKeyLogin: UsageError { .provider(L("error.apiKeyLogin")) }
}

public struct CodexCredentials: Sendable {
    public var accessToken: String
    public var accountID: String?
    public var expiresAt: Date?
}

public enum CodexAuth {
    public static var path: URL {
        let env = ProcessInfo.processInfo.environment
        let base: URL
        if let dir = env["CODEX_HOME"], !dir.isEmpty {
            base = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath)
        } else {
            base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        }
        return base.appendingPathComponent("auth.json")
    }

    public static func load() throws -> CodexCredentials {
        guard let data = try? Data(contentsOf: path) else {
            throw UsageError.notLoggedIn(L("detail.noCodexAuth"))
        }
        return try parse(data)
    }

    public static func parse(_ data: Data) throws -> CodexCredentials {
        guard let root = try? JSON.object(data) else {
            throw UsageError.invalidResponse(L("invalid.codexAuth"))
        }
        guard let tokens = root["tokens"] as? [String: Any],
              let accessToken = JSON.string(tokens["access_token"]) else {
            if JSON.string(root["OPENAI_API_KEY"]) != nil { throw UsageError.codexApiKeyLogin }
            throw UsageError.notLoggedIn(L("detail.noCodexTokens"))
        }
        return CodexCredentials(
            accessToken: accessToken,
            accountID: JSON.string(tokens["account_id"]),
            expiresAt: JWT.expiration(accessToken)
        )
    }
}

public struct CodexProvider: UsageProvider {
    public let id = "codex"
    public let displayName = "Codex"
    static let cliName = "Codex"
    public var http: HTTPClient

    static let endpoint = URL(string: "https://chatgpt.com/backend-api/wham/usage")!

    public init(http: HTTPClient = .shared) {
        self.http = http
    }

    public func fetch() async throws -> UsageSnapshot {
        let creds = try CodexAuth.load()
        if let expiresAt = creds.expiresAt, expiresAt <= Date() {
            throw UsageError.tokenExpired(cliName: Self.cliName)
        }

        var headers = [
            "Authorization": "Bearer \(creds.accessToken)",
            "Accept": "application/json",
            "User-Agent": "codex_cli_rs",
        ]
        if let accountID = creds.accountID {
            headers["ChatGPT-Account-Id"] = accountID
        }
        let (data, response) = try await http.get(Self.endpoint, headers: headers)

        switch response.statusCode {
        case 200..<300:
            return try Self.parseUsage(data, fetchedAt: Date())
        case 401:
            throw UsageError.unauthorized(cliName: Self.cliName)
        case 403:
            throw UsageError.forbidden
        case 429:
            throw UsageError.rateLimited(retryAfter: HTTPClient.retryAfter(response))
        default:
            throw UsageError.http(status: response.statusCode)
        }
    }

    static let weeklyThreshold = 24 * 60 * 60

    public static func parseUsage(_ data: Data, fetchedAt: Date) throws -> UsageSnapshot {
        let root = try JSON.object(data)
        let rateLimit = root["rate_limit"] as? [String: Any]
        let primary = window(rateLimit?["primary_window"], fetchedAt: fetchedAt)
        let secondary = window(rateLimit?["secondary_window"], fetchedAt: fetchedAt)

        var session: RateWindow?
        var weekly: RateWindow?
        // Classify by window length; without it, primary = session and secondary = weekly.
        for (candidate, positionalIsWeekly) in [(primary, false), (secondary, true)] {
            guard let candidate else { continue }
            let isWeekly = candidate.windowSeconds.map { $0 >= weeklyThreshold } ?? positionalIsWeekly
            if isWeekly {
                if weekly == nil { weekly = candidate } else if session == nil { session = candidate }
            } else {
                if session == nil { session = candidate } else if weekly == nil { weekly = candidate }
            }
        }

        return UsageSnapshot(
            session: session,
            weekly: weekly,
            plan: PlanName.display(JSON.string(root["plan_type"])),
            fetchedAt: fetchedAt
        )
    }

    private static func window(_ value: Any?, fetchedAt: Date) -> RateWindow? {
        guard let dict = value as? [String: Any],
              let used = JSON.double(dict["used_percent"]) else { return nil }
        var resetsAt = JSON.double(dict["reset_at"]).map { Date(timeIntervalSince1970: $0) }
        if resetsAt == nil, let after = JSON.double(dict["reset_after_seconds"]) {
            resetsAt = fetchedAt.addingTimeInterval(after)
        }
        return RateWindow(
            usedPercent: used,
            resetsAt: resetsAt,
            windowSeconds: JSON.int(dict["limit_window_seconds"])
        )
    }
}
