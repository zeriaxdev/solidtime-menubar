import SwiftUI

/// The dropdown. Deliberately plain: system materials, no custom chrome, so it
/// reads as part of the menu bar rather than a window pretending to be one.
struct MenuView: View {
    @ObservedObject var model: TimerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().padding(.vertical, 8)

            if let errorMessage = model.errorMessage {
                errorRow(errorMessage)
                Divider().padding(.vertical, 8)
            }

            statsRow
            Divider().padding(.vertical, 8)

            projectList
            Divider().padding(.vertical, 8)

            footer
        }
        .padding(12)
        .frame(width: 280)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: { Task { await model.toggle() } }) {
                Image(systemName: model.status.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 30, height: 30)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .disabled(model.isBusy)
            .help(model.status.running ? "Stop the timer" : "Start the timer")

            VStack(alignment: .leading, spacing: 1) {
                Text(model.status.running ? model.status.label : "Not tracking")
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)

                if model.status.running {
                    // Monospaced digits stop the row from twitching each second.
                    Text(TimerModel.format(model.elapsed))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func errorRow(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 11))
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(title: "Today", totals: model.today)
            Divider().frame(height: 26)
            stat(title: "This week", totals: model.week)
        }
    }

    private func stat(title: String, totals: Totals) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(TimerModel.formatHours(totals.hours))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
            if totals.amount > 0 {
                Text(String(format: "%.2f", totals.amount))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var projectList: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Start on")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)

            if model.projects.isEmpty {
                Text("No projects")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                // Long project lists scroll rather than growing the menu off-screen.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(model.projects.prefix(8)) { project in
                            ProjectRow(
                                project: project,
                                isCurrent: project.id == model.status.projectID,
                                action: { Task { await model.start(project: project) } }
                            )
                        }
                    }
                }
                .frame(maxHeight: 180)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 2) {
            MenuRow(title: "Refresh", shortcut: "⌘R") {
                Task { await model.refresh() }
            }
            MenuRow(title: "Open solidtime", shortcut: "⌘O") {
                if let url = URL(string: "https://app.solidtime.io") {
                    NSWorkspace.shared.open(url)
                }
            }
            MenuRow(title: "Quit", shortcut: "⌘Q") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

/// A project row with its solidtime color as a dot, matching the CLI's output.
private struct ProjectRow: View {
    let project: ProjectSummary
    let isCurrent: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color(hex: project.color) ?? .secondary)
                    .frame(width: 7, height: 7)
                Text(project.name)
                    .font(.system(size: 12))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(isHovering ? Color.primary.opacity(0.08) : .clear,
                        in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct MenuRow: View {
    let title: String
    let shortcut: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 12))
                Spacer(minLength: 12)
                Text(shortcut)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(isHovering ? Color.primary.opacity(0.08) : .clear,
                        in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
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
