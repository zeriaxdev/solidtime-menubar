import AppKit

/// Owns timer state and talks to the CLI. Deliberately free of any UI: the menu
/// reads from it and is told when to redraw.
@MainActor
final class TimerModel {
    private(set) var status = TimerStatus()
    private(set) var projects: [ProjectSummary] = []
    private(set) var today = Totals()
    private(set) var week = Totals()
    private(set) var currency = ""
    private(set) var errorMessage: String?
    private(set) var isBusy = false

    var draftDescription = ""
    var draftProject: ProjectSummary?
    var draftBillable = false

    /// Called whenever anything visible changes.
    var onChange: (() -> Void)?

    /// Seconds between polls. The clock is computed locally from the entry's
    /// start date, so this only needs to catch changes made elsewhere.
    private let pollInterval: TimeInterval = 90
    private var pollTimer: Timer?

    init() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { await self?.refresh() }
        }
        Task { await refresh() }
    }

    /// Live elapsed time, derived rather than stored so it never drifts.
    var elapsed: TimeInterval {
        guard status.running, let start = status.start else { return 0 }
        return max(0, Date().timeIntervalSince(start))
    }

    var menuBarTitle: String {
        status.running ? Self.format(elapsed, includeSeconds: false) : ""
    }

    static func format(_ interval: TimeInterval, includeSeconds: Bool = true) -> String {
        let total = Int(max(0, interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if includeSeconds {
            return String(format: "%d:%02d:%02d", hours, minutes, total % 60)
        }
        return String(format: "%d:%02d", hours, minutes)
    }

    func refresh() async {
        do {
            let snapshot = try await Task.detached { try SolidtimeCLI.snapshot() }.value
            status = snapshot.status
            projects = snapshot.projects
            today = snapshot.today
            week = snapshot.week
            currency = snapshot.currency
            // Partial failures are reported without discarding the good sections.
            errorMessage = snapshot.errors?.first
        } catch {
            errorMessage = error.localizedDescription
        }
        onChange?()
    }

    func toggle() async {
        guard !isBusy else { return }
        isBusy = true
        onChange?()

        // Optimistic: flip the state now so the menu bar reacts on click rather
        // than after a network round trip. refresh() reconciles with reality.
        let wasRunning = status.running
        if wasRunning {
            status = TimerStatus()
        } else {
            status = TimerStatus(
                running: true,
                description: draftDescription,
                project: draftProject?.name,
                projectID: draftProject?.id,
                color: draftProject?.color,
                billable: draftBillable,
                start: Date()
            )
        }
        onChange?()

        do {
            if wasRunning {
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
        }

        isBusy = false
        await refresh()
    }

    /// Picking a project while idle only arms the next entry, the way the web
    /// tracker bar does. While a timer runs it switches immediately, and the
    /// CLI's --force closes the old entry so no time is lost or doubled.
    func choose(project: ProjectSummary) async {
        draftProject = project
        guard status.running, !isBusy else {
            onChange?()
            return
        }

        isBusy = true
        status.project = project.name
        status.projectID = project.id
        status.color = project.color
        onChange?()

        do {
            let description = status.description ?? ""
            let billable = status.billable ?? false
            try await Task.detached {
                try SolidtimeCLI.start(project: project, description: description, billable: billable)
            }.value
        } catch {
            errorMessage = error.localizedDescription
        }

        isBusy = false
        await refresh()
    }
}
