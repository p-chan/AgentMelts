import Foundation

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
    public var monthly: RateWindow?
    public var plan: String?
    public var fetchedAt: Date

    public init(session: RateWindow?, weekly: RateWindow?, monthly: RateWindow? = nil, plan: String?, fetchedAt: Date) {
        self.session = session
        self.weekly = weekly
        self.monthly = monthly
        self.plan = plan
        self.fetchedAt = fetchedAt
    }
}

/// Errors never contain credentials.
public enum UsageError: Error, Equatable, Sendable, LocalizedError {
    case notLoggedIn(String)
    /// The token has expired; using the CLI (named by `cliName`) refreshes it.
    case tokenExpired(cliName: String)
    /// The token was rejected (401); using the CLI refreshes it.
    case unauthorized(cliName: String)
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case http(status: Int)
    case network(String)
    case invalidResponse(String)
    /// A provider-specific error, with a message already localized by the provider.
    case provider(String)

    public var errorDescription: String? {
        switch self {
        case .notLoggedIn(let detail):
            return L("error.notLoggedIn", detail)
        case .tokenExpired(let cliName):
            return L("error.tokenExpired", cliName)
        case .unauthorized(let cliName):
            return L("error.unauthorized", cliName)
        case .forbidden:
            return L("error.forbidden")
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return L("error.rateLimited.seconds", Int(retryAfter.rounded(.up)))
            }
            return L("error.rateLimited")
        case .http(let status):
            return L("error.http", status)
        case .network(let message):
            return L("error.network", message)
        case .invalidResponse(let message):
            return L("error.invalidResponse", message)
        case .provider(let message):
            return message
        }
    }
}

/// A service whose usage an app shows.
public protocol UsageProvider: Sendable {
    /// A stable key, used to store the last snapshot (e.g. "claude").
    var id: String { get }
    /// The service name shown in the UI (e.g. "Claude").
    var displayName: String { get }
    func fetch() async throws -> UsageSnapshot
}
