import AppKit

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // Accessory: menu bar only, no Dock icon and no app switcher entry.
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = TimerModel()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var trackerView: TrackerItemView?
    private var menuBarTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.delegate = self
        statusItem.menu = menu

        model.onChange = { [weak self] in
            self?.updateStatusItem()
            self?.trackerView?.update()
        }

        // The menu bar clock only needs minute resolution, so it ticks slowly.
        menuBarTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateStatusItem() }
        }

        updateStatusItem()
        rebuildMenu()
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let running = model.status.running

        button.image = NSImage(
            systemSymbolName: running ? "timer.circle.fill" : "timer",
            accessibilityDescription: running ? "Tracking" : "Not tracking"
        )
        button.imagePosition = running ? .imageLeading : .imageOnly
        button.title = running ? " " + model.menuBarTitle : ""
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        button.toolTip = running ? model.status.label : "solidtime: not tracking"
    }

    // MARK: - Menu

    func menuWillOpen(_ menu: NSMenu) {
        rebuildMenu()
        // Opening the menu is the moment stale numbers are most visible.
        Task { await model.refresh() }
    }

    func menuDidClose(_ menu: NSMenu) {
        trackerView?.stopClock()
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let tracker = TrackerItemView(model: model)
        trackerView = tracker
        let trackerItem = NSMenuItem()
        trackerItem.view = tracker
        menu.addItem(trackerItem)

        menu.addItem(.separator())

        if let errorMessage = model.errorMessage {
            let item = NSMenuItem(title: errorMessage, action: nil, keyEquivalent: "")
            item.isEnabled = false
            item.attributedTitle = NSAttributedString(
                string: errorMessage,
                attributes: [
                    .foregroundColor: NSColor.systemRed,
                    .font: NSFont.systemFont(ofSize: 11),
                ]
            )
            menu.addItem(item)
            menu.addItem(.separator())
        }

        menu.addItem(statRow(title: "Today", totals: model.today))
        menu.addItem(statRow(title: "This week", totals: model.week))
        menu.addItem(.separator())

        if !model.projects.isEmpty {
            let header = NSMenuItem(title: "Projects", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            let currentID = model.status.running ? model.status.projectID : model.draftProject?.id
            for project in model.projects.prefix(8) {
                let item = NSMenuItem(
                    title: project.name,
                    action: #selector(chooseProject(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = project
                item.image = NSColor.dotImage(hex: project.color)
                item.state = project.id == currentID ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        addItem(title: "Refresh", key: "r", action: #selector(refresh))
        addItem(title: "Open solidtime", key: "o", action: #selector(openWeb))
        menu.addItem(.separator())
        addItem(title: "Quit solidtime", key: "q", action: #selector(quit))
    }

    /// A disabled item carrying its value on the right, the way system menus
    /// present read-only information.
    private func statRow(title: String, totals: Totals) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false

        var value = String(format: "%.2f h", totals.hours)
        if totals.amount > 0 {
            value += String(format: "  ·  %@%.0f", model.currency, totals.amount)
        }

        // A right-aligned tab stop, so both rows line their numbers up instead
        // of landing wherever the default tab interval falls.
        let layout = NSMutableParagraphStyle()
        layout.tabStops = [NSTextTab(textAlignment: .right, location: 190)]

        let text = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: layout,
            ]
        )
        text.append(NSAttributedString(
            string: "\t" + value,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: layout,
            ]
        ))
        item.attributedTitle = text
        return item
    }

    private func addItem(title: String, key: String, action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    // MARK: - Actions

    @objc private func chooseProject(_ sender: NSMenuItem) {
        guard let project = sender.representedObject as? ProjectSummary else { return }
        Task { await model.choose(project: project) }
    }

    @objc private func refresh() {
        Task { await model.refresh() }
    }

    @objc private func openWeb() {
        if let url = URL(string: "https://app.solidtime.io") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
