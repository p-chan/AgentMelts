import AppKit
import Combine
import Foundation
import MeltCore
import SwiftUI

struct ProviderState {
    var snapshot: UsageSnapshot?
    var error: UsageError?
    var isFetching = false
    /// After a 429, skip automatic refreshes until this time.
    var cooldownUntil: Date?
}

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var state: ProviderState

    let provider: any UsageProvider
    /// The bar color in the menu.
    let tint: Color
    private let storage: SnapshotStorage
    private let preferences: Preferences
    private var intervalObserver: AnyCancellable?
    private var loopTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?

    static let defaultCooldown: TimeInterval = 5 * 60
    static let wakeDelay: TimeInterval = 5

    init(provider: any UsageProvider, tint: Color, storage: SnapshotStorage = SnapshotStorage(), preferences: Preferences) {
        self.provider = provider
        self.tint = tint
        self.storage = storage
        self.preferences = preferences
        state = ProviderState(snapshot: storage.snapshot(for: provider.id))

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.wakeDelay * 1_000_000_000))
                await self?.refresh(manual: false)
            }
        }
        startLoop()

        // Apply interval changes (from the UI or the config file) immediately.
        intervalObserver = preferences.$intervalMinutes.dropFirst().removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.startLoop() }
        }
    }

    /// The menu bar text. The logo identifies the provider, so it's not included.
    var menuBarTitle: String {
        // Show the shortest window there is: Codex Plus has no session window, and Copilot has only a monthly one.
        guard let window = state.snapshot?.session ?? state.snapshot?.weekly ?? state.snapshot?.monthly else {
            return "--"
        }
        let percent = Int(window.clampedUsedPercent.rounded())
        return "\(percent)%\(state.error == nil ? "" : "!")"
    }

    var isFetching: Bool { state.isFetching }

    private func startLoop() {
        loopTask?.cancel()
        let interval = UInt64(preferences.intervalMinutes) * 60 * 1_000_000_000
        loopTask = Task { [weak self] in
            await self?.refresh(manual: false)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: interval)
                if Task.isCancelled { break }
                await self?.refresh(manual: false)
            }
        }
    }

    /// A manual refresh runs even during a 429 cooldown.
    func refresh(manual: Bool) async {
        var state = state
        if state.isFetching { return }
        if !manual, let until = state.cooldownUntil, until > Date() { return }

        state.isFetching = true
        self.state = state

        do {
            // Fetch in an unstructured task so restarting the loop (e.g. on an interval change)
            // doesn't cancel an in-flight request; the new loop skips its first refresh while this one finishes.
            let provider = provider
            let snapshot = try await Task { try await provider.fetch() }.value
            state.snapshot = snapshot
            state.error = nil
            state.cooldownUntil = nil
            storage.save(snapshot, for: provider.id)
        } catch let error as UsageError {
            // Keep the last value on failure.
            state.error = error
            if case .rateLimited(let retryAfter) = error {
                state.cooldownUntil = Date().addingTimeInterval(retryAfter ?? Self.defaultCooldown)
            }
        } catch {
            state.error = .network(error.localizedDescription)
        }
        state.isFetching = false
        self.state = state
    }
}
