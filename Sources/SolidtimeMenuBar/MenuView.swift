import SwiftUI

/// Layout constants tuned to match a native macOS menu.
private enum Metrics {
    /// Menus inset their highlight from the popover edge by this much.
    static let gutter: CGFloat = 6
    static let inset: CGFloat = 12
    static let rowHeight: CGFloat = 26
    static let rowRadius: CGFloat = 6
    static let width: CGFloat = 300
    static let fontSize: CGFloat = 13
}

/// The dropdown, laid out like solidtime's own tracker bar: a description field
/// with a project chip, a billable toggle, the clock, and a play button.
struct MenuView: View {
    @ObservedObject var model: TimerModel
    @FocusState private var descriptionFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            tracker
                .padding(.horizontal, Metrics.inset)
                .padding(.top, 12)
                .padding(.bottom, 12)

            if let errorMessage = model.errorMessage {
                separator
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Metrics.inset)
                    .padding(.vertical, 8)
            }

            separator

            stats
                .padding(.horizontal, Metrics.inset)
                .padding(.vertical, 12)

            separator

            projectSection
                .padding(.top, 8)
                .padding(.bottom, 4)

            separator

            VStack(alignment: .leading, spacing: 1) {
                MenuRow(title: "Refresh", shortcut: "R") {
                    Task { await model.refresh() }
                }
                MenuRow(title: "Open solidtime", shortcut: "O") {
                    if let url = URL(string: "https://app.solidtime.io") {
                        NSWorkspace.shared.open(url)
                    }
                }
                MenuRow(title: "Quit", shortcut: "Q") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.bottom, 6)
        }
        .frame(width: Metrics.width)
    }

    private var separator: some View {
        Divider().opacity(0.6)
    }

    // MARK: - Tracker

    private var tracker: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                // Enter starts tracking, matching the web app's input.
                TextField("What are you working on?", text: $model.draftDescription)
                    .textFieldStyle(.plain)
                    .font(.system(size: Metrics.fontSize))
                    .focused($descriptionFocused)
                    .onSubmit { Task { await model.toggle() } }
                    .disabled(model.status.running)
                    .opacity(model.status.running ? 0.55 : 1)

                HStack(spacing: 6) {
                    projectChip
                    billableChip
                    Spacer(minLength: 0)
                    Text(TimerModel.format(model.elapsed))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(model.status.running ? .primary : .secondary)
                }
            }

            Button(action: { Task { await model.toggle() } }) {
                ZStack {
                    Circle()
                        .fill(model.status.running ? Color.red.opacity(0.9) : Color.accentColor)
                        .frame(width: 34, height: 34)
                    Image(systemName: model.status.running ? "stop.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        // The play triangle looks off-centre when centred exactly.
                        .offset(x: model.status.running ? 0 : 1)
                }
            }
            .buttonStyle(.plain)
            .disabled(model.isBusy)
            .help(model.status.running ? "Stop the timer" : "Start the timer")
        }
    }

    /// The current project while running, otherwise the one a new entry will use.
    private var projectChip: some View {
        let project = model.status.running
            ? model.projects.first { $0.id == model.status.projectID }
            : model.draftProject

        return HStack(spacing: 5) {
            Circle()
                .fill(Color(hex: project?.color ?? "") ?? .secondary)
                .frame(width: 7, height: 7)
            Text(project?.name ?? "No Project")
                .font(.system(size: 11))
                .foregroundStyle(project == nil ? .secondary : .primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.08), in: Capsule())
    }

    private var billableChip: some View {
        let isBillable = model.status.running ? (model.status.billable ?? false) : model.draftBillable

        return Button(action: { model.draftBillable.toggle() }) {
            Image(systemName: "eurosign")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isBillable ? Color.accentColor : Color.secondary)
                .frame(width: 22, height: 21)
                .background(
                    isBillable ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
        .buttonStyle(.plain)
        .disabled(model.status.running)
        .help("Mark the entry billable")
    }

    // MARK: - Stats

    private var stats: some View {
        HStack(alignment: .top, spacing: 0) {
            stat(title: "Today", totals: model.today)
            stat(title: "This week", totals: model.week)
        }
    }

    private func stat(title: String, totals: Totals) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(String(format: "%.2f", totals.hours))
                    .font(.system(size: 16, weight: .medium).monospacedDigit())
                Text("h")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                if totals.amount > 0 {
                    Text(String(format: "%.0f", totals.amount))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Projects

    private var projectSection: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Projects")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Metrics.inset)
                .padding(.bottom, 4)

            if model.projects.isEmpty {
                Text(model.errorMessage == nil ? "No projects" : "Could not load projects")
                    .font(.system(size: Metrics.fontSize))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, Metrics.inset)
                    .padding(.vertical, 4)
            } else {
                // A plain VStack, not a ScrollView: inside a ScrollView the rows
                // size to their content and never fill the menu's width.
                ForEach(model.projects.prefix(6)) { project in
                    ProjectRow(
                        project: project,
                        isCurrent: project.id == currentProjectID,
                        action: { Task { await model.choose(project: project) } }
                    )
                }
            }
        }
    }

    private var currentProjectID: String? {
        model.status.running ? model.status.projectID : model.draftProject?.id
    }
}

/// A highlightable row. Hover paints the accent colour across the full width and
/// flips the label to white, which is what makes it read as a real menu item.
private struct HighlightRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: (Bool) -> Content

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            content(isHovering)
                .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
                .padding(.horizontal, Metrics.inset - Metrics.gutter)
                .background(
                    RoundedRectangle(cornerRadius: Metrics.rowRadius)
                        .fill(isHovering ? Color.accentColor : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Metrics.gutter)
        .onHover { isHovering = $0 }
    }
}

private struct ProjectRow: View {
    let project: ProjectSummary
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        HighlightRow(action: action) { isHovering in
            HStack(spacing: 9) {
                Circle()
                    .fill(Color(hex: project.color) ?? .secondary)
                    .frame(width: 8, height: 8)
                Text(project.name)
                    .font(.system(size: Metrics.fontSize))
                    .foregroundStyle(isHovering ? Color.white : Color.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isHovering ? Color.white : Color.secondary)
                }
            }
        }
    }
}

private struct MenuRow: View {
    let title: String
    /// The key of a ⌘ shortcut, without the modifier glyph.
    let shortcut: String
    let action: () -> Void

    var body: some View {
        HighlightRow(action: action) { isHovering in
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: Metrics.fontSize))
                    .foregroundStyle(isHovering ? Color.white : Color.primary)
                Spacer(minLength: 8)
                Text("⌘\(shortcut)")
                    .font(.system(size: Metrics.fontSize))
                    .foregroundStyle(isHovering ? Color.white.opacity(0.75) : Color.secondary)
            }
        }
        .keyboardShortcut(KeyEquivalent(Character(shortcut.lowercased())), modifiers: .command)
    }
}

extension Color {
    /// Parses solidtime's `#rrggbb` project colors.
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let number = UInt32(value, radix: 16) else { return nil }

        self.init(
            .sRGB,
            red: Double((number >> 16) & 0xFF) / 255,
            green: Double((number >> 8) & 0xFF) / 255,
            blue: Double(number & 0xFF) / 255
        )
    }
}
