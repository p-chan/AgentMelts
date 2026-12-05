import MeltCore
import SwiftUI

/// The usage panel embedded at the top of the menu.
struct ProviderPanel: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            ProviderSection(id: store.id, state: store.state, now: context.date)
                // Align horizontally with menu item text (standard padding).
                .padding(.horizontal)
                // Vertically, add to the menu's own inset to match the spacing around separators.
                .padding(.top, Spacing.panelTop)
                .padding(.bottom, Spacing.panelBottom)
                .frame(width: 280)
        }
    }
}

/// Spacing in the embedded view, derived from one base unit.
private enum Spacing {
    static let unit: CGFloat = 4
    /// Within an item (title, bar, caption).
    static let item = unit * 2
    /// Between items.
    static let group = unit * 4
    static let panelTop = unit * 2
    static let panelBottom = unit * 2
}

private struct ProviderSection: View {
    let id: ProviderID
    let state: ProviderState
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.group) {
            HStack(alignment: .firstTextBaseline) {
                Text(id.displayName).font(.headline)
                if let plan = state.snapshot?.plan {
                    Text(plan).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let fetchedAt = state.snapshot?.fetchedAt {
                    Text(Format.updated(fetchedAt, now: now))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if let snapshot = state.snapshot {
                // Omit windows the API doesn't return (e.g. the session window on Codex Plus).
                if let session = snapshot.session {
                    WindowRow(title: L("panel.session"), tint: id.barColor, window: session, now: now)
                }
                if let weekly = snapshot.weekly {
                    WindowRow(title: L("panel.weekly"), tint: id.barColor, window: weekly, now: now)
                }
                if snapshot.session == nil, snapshot.weekly == nil {
                    Text(L("panel.noLimits")).font(.callout).foregroundStyle(.secondary)
                }
            } else if state.error == nil {
                Text(L("panel.loading")).font(.callout).foregroundStyle(.secondary)
            }

            if let error = state.error {
                Label(error.errorDescription ?? L("panel.error"), systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let until = state.cooldownUntil, until > now {
                Text(L("panel.cooldown", Format.time(until)))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct WindowRow: View {
    let title: String
    let tint: Color
    let window: RateWindow
    let now: Date

    private var usageText: Text {
        Text(L("panel.usage", title, Int(window.clampedUsedPercent.rounded())))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.item) {
            HStack(alignment: .firstTextBaseline) {
                // One sentence ("Session 35% used") so word spacing is consistent.
                usageText.font(.callout.monospacedDigit().bold())
                Spacer()
                if let resetsAt = window.resetsAt {
                    Text(Format.until(resetsAt, now: now)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            UsageBar(fraction: window.clampedUsedPercent / 100, tint: tint)
        }
    }
}

/// Time and date formatting, delegated to the system for the current language.
enum Format {
    static func until(_ date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return L("panel.resetPending") }
        // Round up to the minute (so 30 seconds left isn't shown as "0 min").
        let rounded = (seconds / 60).rounded(.up) * 60
        return L("panel.resetsIn", durationFormatter.string(from: rounded) ?? "")
    }

    static func updated(_ date: Date, now: Date) -> String {
        if now.timeIntervalSince(date) < 60 { return L("panel.updatedJustNow") }
        // Use the same formatter as "1h 38m", with only the largest unit.
        return L("panel.updated", agoFormatter.string(from: now.timeIntervalSince(date)) ?? "")
    }

    static func time(_ date: Date) -> String { timeFormatter.string(from: date) }

    private static let durationFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = AppLanguage.locale
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter
    }()

    private static let agoFormatter: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = AppLanguage.locale
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 1
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("jmm")
        return formatter
    }()
}

/// The usage bar. Inside a menu, ProgressView draws in inactive gray
/// and ignores the tint, so draw it with shapes.
private struct UsageBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(tint).frame(width: geometry.size.width * fraction)
            }
        }
        .frame(height: Spacing.unit)
    }
}

extension ProviderID {
    /// The bar color.
    var barColor: Color {
        switch self {
        // Claude's brand color (the "claude" color in Claude Code's theme).
        case .claude: return Color(red: 215 / 255, green: 119 / 255, blue: 87 / 255)
        // White; black in light mode so it stays visible.
        case .codex: return .primary
        }
    }
}
