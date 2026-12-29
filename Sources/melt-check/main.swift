import Foundation
import ClaudeUsage
import CodexUsage
import CopilotUsage
import MeltCore

// Fetches once without UI and prints the result. Never prints tokens.

func describe(_ window: RateWindow?) -> String {
    guard let window else { return "--" }
    let reset = window.resetsAt.map { ISO8601DateFormatter().string(from: $0) } ?? "?"
    return String(format: "%.1f%% used (%.0f%% left), resets %@", window.usedPercent, window.remainingPercent, reset)
}

let providers: [any UsageProvider] = [ClaudeProvider(), CodexProvider(), CopilotProvider()]
var failed = false

for provider in providers {
    do {
        let snapshot = try await provider.fetch()
        print("[\(provider.displayName)] Plan: \(snapshot.plan ?? "?")")
        print("  Session: \(describe(snapshot.session))")
        print("  Weekly:  \(describe(snapshot.weekly))")
        print("  Monthly: \(describe(snapshot.monthly))")
    } catch {
        failed = true
        print("[\(provider.displayName)] Error: \((error as? LocalizedError)?.errorDescription ?? "\(type(of: error))")")
    }
}

exit(failed ? 1 : 0)
