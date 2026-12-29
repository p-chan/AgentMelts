import Foundation
import MeltCore

extension Bundle {
    /// CopilotUsage's resources. See `Bundle.appResources(target:)`.
    static let resources = Bundle.appResources(target: "CopilotUsage") ?? .module
}

/// Looks up a string in this module's translations.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = NSLocalizedString(key, bundle: .resources, comment: "")
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

extension UsageError {
    static func copilotReloginRequired(command: String) -> UsageError { .provider(L("error.reloginRequired", command)) }
    static func copilotTokenNotFound(login: String) -> UsageError { .provider(L("error.tokenNotFound", login)) }
    static func copilotUnsupportedHost(_ host: String) -> UsageError { .provider(L("error.unsupportedHost", host)) }
    static var copilotKeychainTimeout: UsageError { .provider(L("error.keychainTimeout")) }
    static func copilotKeychainFailed(status: Int32) -> UsageError { .provider(L("error.keychainFailed", Int(status))) }
}

// MARK: - Credentials

public struct CopilotCredentials: Sendable {
    public var token: String
    /// The command that logs in again to where the token came from.
    public var loginCommand: String
}

/// Finds the token that Copilot CLI would use: its own login, or else the GitHub CLI's.
/// Once Copilot CLI has a login, its errors are reported rather than falling back,
/// so the app never fetches the usage of an account that Copilot CLI doesn't use.
public enum CopilotAuth {
    public static func load() async throws -> CopilotCredentials {
        if let account = try CopilotCLIAuth.currentAccount() {
            return CopilotCredentials(token: try await CopilotCLIAuth.loadToken(account), loginCommand: "copilot login")
        }
        return CopilotCredentials(token: try await GitHubCLIAuth.loadToken(), loginCommand: "gh auth login")
    }
}

/// The login made with `copilot login`.
enum CopilotCLIAuth {
    struct Account: Equatable {
        var host: String
        var login: String
    }

    static let service = "copilot-cli"
    static let supportedHost = "https://github.com"

    static var configPath: URL {
        let env = ProcessInfo.processInfo.environment
        let base: URL
        if let dir = env["COPILOT_HOME"], !dir.isEmpty {
            base = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath)
        } else {
            base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".copilot")
        }
        return base.appendingPathComponent("config.json")
    }

    /// The account of the latest login, or nil if Copilot CLI has no login of its own.
    static func currentAccount() throws -> Account? {
        let data: Data
        do {
            data = try Data(contentsOf: configPath)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw UsageError.invalidResponse(L("invalid.copilotConfig"))
        }
        return try parseAccount(data)
    }

    static func parseAccount(_ data: Data) throws -> Account? {
        // The file starts with // comment lines, which JSONSerialization rejects.
        let json = String(decoding: data, as: UTF8.self)
            .split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        guard let root = try? JSON.object(Data(json.utf8)) else {
            throw UsageError.invalidResponse(L("invalid.copilotConfig"))
        }
        let accounts = (root["loggedInUsers"] as? [Any] ?? []).compactMap(account)
        guard !accounts.isEmpty else { return nil }
        // Ignore a latest login that has been logged out since.
        if let last = account(root["lastLoggedInUser"]), accounts.contains(last) { return last }
        return accounts.first
    }

    private static func account(_ value: Any?) -> Account? {
        guard let dict = value as? [String: Any],
              let host = JSON.string(dict["host"]),
              let login = JSON.string(dict["login"]) else { return nil }
        return Account(host: host, login: login)
    }

    static func loadToken(_ account: Account) async throws -> String {
        guard account.host == supportedHost else { throw UsageError.copilotUnsupportedHost(account.host) }
        // Copilot CLI saves the token under both names; try the one without the suffix in case only it exists.
        let name = "\(account.host):\(account.login)"
        for keychainAccount in ["\(name):github", name] {
            if let token = try await Keychain.password(service: service, account: keychainAccount) { return token }
        }
        throw UsageError.copilotTokenNotFound(login: account.login)
    }
}

/// The login made with `gh auth login`.
enum GitHubCLIAuth {
    static let service = "gh:github.com"

    static func loadToken() async throws -> String {
        // gh stores one item per account, plus one with an empty account name for the active account.
        guard let password = try await Keychain.password(service: service, account: "") else {
            throw UsageError.notLoggedIn(L("detail.noLogin"))
        }
        guard let token = decodePassword(password) else {
            throw UsageError.invalidResponse(L("invalid.ghToken"))
        }
        return token
    }

    /// gh saves through the go-keyring library, which prefixes the value with its encoding.
    static func decodePassword(_ password: String) -> String? {
        let prefix = "go-keyring-base64:"
        guard password.hasPrefix(prefix) else { return password }
        guard let data = Data(base64Encoded: String(password.dropFirst(prefix.count))), !data.isEmpty else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// Reads the keychain by running `/usr/bin/security` as a subprocess.
enum Keychain {
    static let timeout: TimeInterval = 60

    /// Returns nil when the item doesn't exist (exit 44) or is empty.
    static func password(service: String, account: String) async throws -> String? {
        let output: Subprocess.Output
        do {
            output = try await Subprocess.run(
                "/usr/bin/security",
                ["find-generic-password", "-s", service, "-a", account, "-w"],
                timeout: timeout
            )
        } catch is Subprocess.TimeoutError {
            throw UsageError.copilotKeychainTimeout
        } catch {
            throw UsageError.copilotKeychainFailed(status: -1)
        }

        switch output.status {
        case 0:
            let text = String(decoding: output.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        case 44:
            return nil
        default:
            throw UsageError.copilotKeychainFailed(status: output.status)
        }
    }
}

// MARK: - Provider

public struct CopilotProvider: UsageProvider {
    public let id = "copilot"
    public let displayName = "GitHub Copilot"
    public var http: HTTPClient

    static let endpoint = URL(string: "https://api.github.com/copilot_internal/user")!

    public init(http: HTTPClient = .shared) {
        self.http = http
    }

    public func fetch() async throws -> UsageSnapshot {
        let creds = try await CopilotAuth.load()
        let (data, response) = try await http.get(Self.endpoint, headers: [
            "Authorization": "Bearer \(creds.token)",
            "Accept": "application/json",
            "User-Agent": "CopilotMelt",
        ])

        switch response.statusCode {
        case 200..<300:
            return try Self.parseUsage(data, fetchedAt: Date())
        case 401:
            // Using the CLI doesn't refresh these tokens, so ask for a new login.
            throw UsageError.copilotReloginRequired(command: creds.loginCommand)
        case 403:
            throw UsageError.forbidden
        case 429:
            throw UsageError.rateLimited(retryAfter: HTTPClient.retryAfter(response))
        default:
            throw UsageError.http(status: response.statusCode)
        }
    }

    public static func parseUsage(_ data: Data, fetchedAt: Date) throws -> UsageSnapshot {
        let root = try JSON.object(data)
        let quotas = root["quota_snapshots"] as? [String: Any]
        let resetsAt = JSON.string(root["quota_reset_date_utc"]).flatMap(ISO8601.parse)
        return UsageSnapshot(
            session: nil,
            weekly: nil,
            // The quota that model usage counts against; chat and completions are unlimited on paid plans.
            monthly: window(quotas?["premium_interactions"], resetsAt: resetsAt),
            plan: PlanName.display(JSON.string(root["copilot_plan"])),
            fetchedAt: fetchedAt
        )
    }

    private static func window(_ value: Any?, resetsAt: Date?) -> RateWindow? {
        guard let dict = value as? [String: Any],
              dict["unlimited"] as? Bool != true,
              let remaining = JSON.double(dict["percent_remaining"]) else { return nil }
        return RateWindow(usedPercent: 100 - remaining, resetsAt: resetsAt)
    }
}
