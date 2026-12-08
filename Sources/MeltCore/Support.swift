import Foundation

// MARK: - Resources

extension Bundle {
    /// The SwiftPM resource bundle of `target` inside the app's Contents/Resources, where build-app.sh copies it.
    ///
    /// The `Bundle.module` that SwiftPM generates looks in Contents/Resources only with some toolchains.
    /// With others, it looks next to Contents and in the build directory, so an app built elsewhere crashes at launch.
    /// Returns nil outside an app (tests and `swift run`), where `Bundle.module` finds the bundle in the build directory.
    public static func appResources(target: String) -> Bundle? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("AgentMelts_\(target).bundle") else {
            return nil
        }
        return Bundle(url: url)
    }

    /// MeltCore's resources.
    static let resources = Bundle.appResources(target: "MeltCore") ?? .module
}

// MARK: - Localization

/// Looks up a string in MeltCore's translations.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = NSLocalizedString(key, bundle: .resources, comment: "")
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

// MARK: - HTTP

public struct HTTPClient: Sendable {
    public static let shared = HTTPClient()

    private let session: URLSession

    public init(timeout: TimeInterval = 20) {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        session = URLSession(configuration: config)
    }

    public func get(_ url: URL, headers: [String: String]) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw UsageError.invalidResponse(L("invalid.notHTTP"))
            }
            return (data, http)
        } catch let error as UsageError {
            throw error
        } catch let error as URLError {
            throw UsageError.network(error.localizedDescription)
        } catch {
            throw UsageError.network(error.localizedDescription)
        }
    }

    /// The longest Retry-After we honor, so a bogus value can't pause refreshing indefinitely.
    static let maxRetryAfter: TimeInterval = 24 * 60 * 60

    /// Converts Retry-After (seconds or an HTTP date) to seconds, clamped to 0...maxRetryAfter.
    public static func retryAfter(_ response: HTTPURLResponse, now: Date = Date()) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let seconds = Double(value), seconds.isFinite { return min(max(0, seconds), maxRetryAfter) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: value) { return min(max(0, date.timeIntervalSince(now)), maxRetryAfter) }
        return nil
    }
}

// MARK: - JSON

public enum JSON {
    public static func object(_ data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            throw UsageError.invalidResponse(L("invalid.notJSONObject"))
        }
        return dict
    }

    public static func double(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber:
            // Don't treat JSON true/false as numbers.
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.doubleValue
        case let string as String:
            return Double(string)
        default:
            return nil
        }
    }

    public static func int(_ value: Any?) -> Int? {
        // Int(_:) traps on NaN, infinity, or out-of-range values.
        guard let value = double(value), value.isFinite, abs(value) < 1e15 else { return nil }
        return Int(value)
    }

    public static func string(_ value: Any?) -> String? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return string
    }
}

// MARK: - ISO8601

public enum ISO8601 {
    public static func parse(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: string) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: string) { return date }

        // Retry without fractional seconds (e.g. 6 digits).
        if let range = string.range(of: #"\.\d+"#, options: .regularExpression) {
            var stripped = string
            stripped.removeSubrange(range)
            return plain.date(from: stripped)
        }
        return nil
    }
}

// MARK: - JWT

public enum JWT {
    /// Extracts the payload without verifying the signature.
    public static func payload(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 { base64 += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    public static func expiration(_ token: String) -> Date? {
        guard let exp = JSON.double(payload(token)?["exp"]) else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
}

// MARK: - Subprocess

public enum Subprocess {
    public struct Output: Sendable {
        public let status: Int32
        public let stdout: Data
        public let stderr: Data
    }

    public struct TimeoutError: Error {}

    public static func run(_ path: String, _ arguments: [String], timeout: TimeInterval) async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    continuation.resume(returning: try runBlocking(path, arguments, timeout: timeout))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private final class Box: @unchecked Sendable {
        var data = Data()
    }

    private static func runBlocking(_ path: String, _ arguments: [String], timeout: TimeInterval) throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()

        // Keep reading while waiting so the pipes don't fill up.
        let out = Box()
        let err = Box()
        let readers = DispatchGroup()
        DispatchQueue.global(qos: .utility).async(group: readers) {
            out.data = outPipe.fileHandleForReading.readDataToEndOfFile()
        }
        DispatchQueue.global(qos: .utility).async(group: readers) {
            err.data = errPipe.fileHandleForReading.readDataToEndOfFile()
        }

        if finished.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
            _ = readers.wait(timeout: .now() + 2)
            throw TimeoutError()
        }
        readers.wait()
        return Output(status: process.terminationStatus, stdout: out.data, stderr: err.data)
    }
}

// MARK: - Plan

public enum PlanName {
    public static func display(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        return raw.split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}
