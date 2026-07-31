import Foundation
import SwiftUI

/// Holds everything the menu shows. The clock ticks locally from the entry's
/// start timestamp; the API is polled far less often than once a second.
@MainActor
final class TimerModel: ObservableObject {
    @Published private(set) var status: TimerStatus = .idle
    @Published private(set) var projects: [ProjectSummary] = []
    @Published private(set) var today: Totals = .zero
    @Published private(set) var week: Totals = .zero
    @Published private(set) var errorMessage: String?
    @Published private(set) var isBusy = false

    @Published var draftDescription = ""
    @Published var draftProject: ProjectSummary?
    @Published var draftBillable = false

    /// Seconds between API polls. The visible clock updates every second
    /// regardless, so this only needs to catch changes made elsewhere.
    private let pollInterval: TimeInterval = 60
    private var clockTimer: Timer?
    private var pollTimer: Timer?

    /// Recomputed every tick so the menu bar clock advances without an API call.
    @Published private(set) var elapsed: TimeInterval = 0

    init() {
        startTimers()
        Task { await refresh() }
    }

    // No deinit: the model lives as long as the app, and Swift 6 will not let a
    // nonisolated deinit touch main-actor state anyway.

    private func startTimers() {
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
    }

    private func tick() {
        guard status.running, let start = status.start else {
            elapsed = 0
            return
        }
        elapsed = max(0, Date().timeIntervalSince(start))
    }

    /// The menu bar title: a clock while running, nothing while idle so the
    /// icon stays compact.
    var menuBarTitle: String {
        status.running ? Self.format(elapsed) : ""
    }

    static func format(_ interval: TimeInterval) -> String {
        let total = Int(max(0, interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func formatHours(_ hours: Double) -> String {
        String(format: "%.2f h", hours)
    }

    func refresh() async {
        do {
            let status = try await Task.detached { try SolidtimeCLI.status() }.value
            let today = try await Task.detached { try SolidtimeCLI.totals(period: "--today") }.value
            let week = try await Task.detached { try SolidtimeCLI.totals(period: "--this-week") }.value

            self.status = status
            self.today = today
            self.week = week
            self.errorMessage = nil
            tick()

            // Reloaded every poll rather than once: a first failure used to leave
            // the list permanently empty.
            projects = try await Task.detached { try SolidtimeCLI.projects() }.value
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggle() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            if status.running {
                try await Task.detached { try SolidtimeCLI.stop() }.value
            } else {
                let project = draftProject
                let description = draftDescription
                let billable = draftBillable
                try await Task.detached {
                    try SolidtimeCLI.start(project: project, description: description, billable: billable)
                }.value
                draftDescription = ""
            }
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        await refresh()
    }

    /// Picking a project while idle only arms the next entry, the way the web
    /// tracker bar does. While a timer runs it switches immediately, and the
    /// CLI's --force closes the old entry so no time is lost or doubled.
    func choose(project: ProjectSummary) async {
        draftProject = project
        guard status.running else { return }
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let description = status.description ?? ""
            let billable = status.billable ?? false
            try await Task.detached {
                try SolidtimeCLI.start(project: project, description: description, billable: billable)
            }.value
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        await refresh()
    }
}
