import Foundation

// MARK: - Credentials

public struct ClaudeCredentials: Sendable {
    public var accessToken: String
    public var expiresAt: Date?
    public var scopes: [String]
    public var subscriptionType: String?
    public var rateLimitTier: String?
}

/// Where Claude credentials come from. A protocol so it can be swapped out.
public protocol ClaudeCredentialSource: Sendable {
    func load() async throws -> ClaudeCredentials
}

public enum ClaudeCredentialParser {
    public static func parse(_ data: Data) throws -> ClaudeCredentials {
        guard let root = try? JSON.object(data) else {
            throw UsageError.invalidResponse(L("invalid.claudeCredentials"))
        }
        guard let oauth = root["claudeAiOauth"] as? [String: Any] else {
            if root["mcpOAuth"] != nil { throw UsageError.reloginRequired }
            throw UsageError.notLoggedIn(L("detail.noClaudeAiOauth"))
        }
        guard let token = JSON.string(oauth["accessToken"]) else {
            throw UsageError.reloginRequired
        }
        let expiresAt = JSON.double(oauth["expiresAt"]).map { Date(timeIntervalSince1970: $0 / 1000) }
        return ClaudeCredentials(
            accessToken: token,
            expiresAt: expiresAt,
            scopes: (oauth["scopes"] as? [String]) ?? [],
            subscriptionType: JSON.string(oauth["subscriptionType"]),
            rateLimitTier: JSON.string(oauth["rateLimitTier"])
        )
    }
}

public struct ClaudeFileCredentialSource: ClaudeCredentialSource {
    public init() {}

    public static var path: URL {
        let env = ProcessInfo.processInfo.environment
        let base: URL
        if let dir = env["CLAUDE_CONFIG_DIR"], !dir.isEmpty {
            base = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath)
        } else {
            base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        }
        return base.appendingPathComponent(".credentials.json")
    }

    public func load() async throws -> ClaudeCredentials {
        guard let data = try? Data(contentsOf: Self.path) else {
            throw UsageError.notLoggedIn(L("detail.noClaudeCredentials"))
        }
        return try ClaudeCredentialParser.parse(data)
    }
}

/// Reads the keychain by running `/usr/bin/security` as a subprocess.
/// Falls back to the file only when the item doesn't exist (exit 44), not on denial or timeout.
public struct ClaudeKeychainCLICredentialSource: ClaudeCredentialSource {
    public var service: String
    public var timeout: TimeInterval
    public var fallback: ClaudeCredentialSource

    public init(
        service: String = "Claude Code-credentials",
        timeout: TimeInterval = 60,
        fallback: ClaudeCredentialSource = ClaudeFileCredentialSource()
    ) {
        self.service = service
        self.timeout = timeout
        self.fallback = fallback
    }

    public func load() async throws -> ClaudeCredentials {
        let output: Subprocess.Output
        do {
            output = try await Subprocess.run(
                "/usr/bin/security",
                ["find-generic-password", "-s", service, "-w"],
                timeout: timeout
            )
        } catch is Subprocess.TimeoutError {
            throw UsageError.keychainTimeout
        } catch {
            throw UsageError.keychainFailed(status: -1)
        }

        switch output.status {
        case 0:
            return try ClaudeCredentialParser.parse(Self.decodePassword(output.stdout))
        case 44:
            return try await fallback.load()
        default:
            throw UsageError.keychainFailed(status: output.status)
        }
    }

    /// `security -w` prints hex when the value has non-printable characters; decode it.
    static func decodePassword(_ stdout: Data) -> Data {
        let text = String(decoding: stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "{" { return Data(text.utf8) }
        if text.count % 2 == 0, text.allSatisfy(\.isHexDigit) {
            var bytes = [UInt8]()
            bytes.reserveCapacity(text.count / 2)
            var index = text.startIndex
            while index < text.endIndex {
                let next = text.index(index, offsetBy: 2)
                guard let byte = UInt8(text[index..<next], radix: 16) else { return Data(text.utf8) }
                bytes.append(byte)
                index = next
            }
            return Data(bytes)
        }
        return Data(text.utf8)
    }
}

// MARK: - Provider

public struct ClaudeProvider: UsageProvider {
    public let id: ProviderID = .claude
    public var credentials: ClaudeCredentialSource
    public var http: HTTPClient

    static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    public init(credentials: ClaudeCredentialSource = ClaudeKeychainCLICredentialSource(), http: HTTPClient = .shared) {
        self.credentials = credentials
        self.http = http
    }

    public func fetch() async throws -> UsageSnapshot {
        let creds = try await credentials.load()
        let now = Date()
        // Don't send an expired token (we never refresh it ourselves).
        if let expiresAt = creds.expiresAt, expiresAt <= now {
            throw UsageError.tokenExpired(.claude)
        }
        if !creds.scopes.isEmpty, !creds.scopes.contains("user:profile") {
            throw UsageError.missingScope
        }

        let (data, response) = try await http.get(Self.endpoint, headers: [
            "Authorization": "Bearer \(creds.accessToken)",
            "anthropic-beta": "oauth-2025-04-20",
            "Accept": "application/json",
            "User-Agent": "claude-code/2.1.0",
        ])

        switch response.statusCode {
        case 200..<300:
            return try Self.parseUsage(data, plan: Self.planName(creds), fetchedAt: Date())
        case 401:
            throw UsageError.unauthorized(.claude)
        case 403:
            let body = String(decoding: data, as: UTF8.self)
            throw body.contains("user:profile") ? UsageError.missingScope : UsageError.forbidden
        case 429:
            throw UsageError.rateLimited(retryAfter: HTTPClient.retryAfter(response))
        default:
            throw UsageError.http(status: response.statusCode)
        }
    }

    static func planName(_ creds: ClaudeCredentials) -> String? {
        guard var name = PlanName.display(creds.subscriptionType) else { return nil }
        // Append the multiplier when rateLimitTier looks like "default_claude_max_20x".
        if let tier = creds.rateLimitTier,
           let range = tier.range(of: #"\d+x$"#, options: .regularExpression) {
            name += " \(tier[range])"
        }
        return name
    }

    public static func parseUsage(_ data: Data, plan: String?, fetchedAt: Date) throws -> UsageSnapshot {
        let root = try JSON.object(data)
        let weekly = window(root["seven_day"]) ?? window(root["seven_day_oauth_apps"])
        return UsageSnapshot(
            session: window(root["five_hour"]),
            weekly: weekly,
            plan: plan,
            fetchedAt: fetchedAt
        )
    }

    private static func window(_ value: Any?) -> RateWindow? {
        guard let dict = value as? [String: Any],
              let utilization = JSON.double(dict["utilization"]) else { return nil }
        let resetsAt = JSON.string(dict["resets_at"]).flatMap(ISO8601.parse)
        return RateWindow(usedPercent: utilization, resetsAt: resetsAt)
    }
}
