import Foundation

public enum ProviderID: String, CaseIterable, Sendable, Codable {
    case claude
    case codex

    public var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        }
    }

    /// A one-letter label for the menu bar.
    public var shortLabel: String {
        switch self {
        case .claude: return "C"
        case .codex: return "X"
        }
    }
}

public struct RateWindow: Sendable, Equatable, Codable {
    /// Percent used, 0–100.
    public var usedPercent: Double
    public var resetsAt: Date?
    public var windowSeconds: Int?

    public init(usedPercent: Double, resetsAt: Date?, windowSeconds: Int? = nil) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.windowSeconds = windowSeconds
    }

    /// Percent used, clamped to 0–100 for display.
    public var clampedUsedPercent: Double {
        max(0, min(100, usedPercent))
    }

    /// Percent remaining, 0–100.
    public var remainingPercent: Double {
        max(0, min(100, 100 - usedPercent))
    }
}

public struct UsageSnapshot: Sendable, Equatable, Codable {
    public var session: RateWindow?
    public var weekly: RateWindow?
    public var plan: String?
    public var fetchedAt: Date

    public init(session: RateWindow?, weekly: RateWindow?, plan: String?, fetchedAt: Date) {
        self.session = session
        self.weekly = weekly
        self.plan = plan
        self.fetchedAt = fetchedAt
    }
}

/// Errors never contain credentials.
public enum UsageError: Error, Equatable, Sendable, LocalizedError {
    case notLoggedIn(String)
    case reloginRequired
    case apiKeyLogin
    case tokenExpired(ProviderID)
    case unauthorized(ProviderID)
    case missingScope
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case keychainTimeout
    case keychainFailed(status: Int32)
    case http(status: Int)
    case network(String)
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .notLoggedIn(let detail):
            return L("error.notLoggedIn", detail)
        case .reloginRequired:
            return L("error.reloginRequired")
        case .apiKeyLogin:
            return L("error.apiKeyLogin")
        case .tokenExpired(let provider):
            return L("error.tokenExpired", provider.cliName)
        case .unauthorized(let provider):
            return L("error.unauthorized", provider.cliName)
        case .missingScope:
            return L("error.missingScope")
        case .forbidden:
            return L("error.forbidden")
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return L("error.rateLimited.seconds", Int(retryAfter.rounded(.up)))
            }
            return L("error.rateLimited")
        case .keychainTimeout:
            return L("error.keychainTimeout")
        case .keychainFailed(let status):
            return L("error.keychainFailed", Int(status))
        case .http(let status):
            return L("error.http", status)
        case .network(let message):
            return L("error.network", message)
        case .invalidResponse(let message):
            return L("error.invalidResponse", message)
        }
    }
}

extension ProviderID {
    /// The CLI name used in error messages.
    var cliName: String {
        switch self {
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        }
    }
}

public protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    func fetch() async throws -> UsageSnapshot
}
