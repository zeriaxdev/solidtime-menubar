import AppKit

/// The one thing a real NSMenu cannot draw: a text field with a play button.
/// Everything else in the menu is a plain NSMenuItem, so it inherits the
/// system's highlight, materials and dismissal behaviour for free.
@MainActor
final class TrackerItemView: NSView {
    private let field = NSTextField()
    private let button = NSButton()
    private let clock = NSTextField(labelWithString: "0:00:00")
    private let projectDot = NSView()
    private let projectLabel = NSTextField(labelWithString: "No Project")
    private let billableButton = NSButton()

    private weak var model: TimerModel?
    private var clockTimer: Timer?

    init(model: TimerModel) {
        self.model = model
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 58))
        // Track the menu's width instead of forcing it wider than the items.
        autoresizingMask = [.width]
        build()
        // Only ticks while the menu is open, so an idle app costs nothing.
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateClock() }
        }
        update()
    }

    required init?(coder: NSCoder) { nil }

    /// Called when the menu closes: an invisible clock has nothing to update.
    func stopClock() {
        clockTimer?.invalidate()
        clockTimer = nil
    }

    private func build() {
        field.placeholderString = "What are you working on?"
        field.font = .systemFont(ofSize: 13)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.target = self
        field.action = #selector(submit)
        field.translatesAutoresizingMaskIntoConstraints = false
        addSubview(field)

        projectDot.wantsLayer = true
        projectDot.layer?.cornerRadius = 4
        projectDot.layer?.backgroundColor = NSColor.tertiaryLabelColor.cgColor
        projectDot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(projectDot)

        projectLabel.font = .systemFont(ofSize: 11)
        projectLabel.textColor = .secondaryLabelColor
        projectLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(projectLabel)

        billableButton.title = ""
        billableButton.image = NSImage(
            systemSymbolName: "dollarsign.circle",
            accessibilityDescription: "Billable"
        )
        billableButton.isBordered = false
        billableButton.setButtonType(.toggle)
        billableButton.imageScaling = .scaleProportionallyDown
        billableButton.target = self
        billableButton.action = #selector(toggleBillable)
        billableButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(billableButton)

        clock.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        clock.textColor = .secondaryLabelColor
        clock.translatesAutoresizingMaskIntoConstraints = false
        addSubview(clock)

        button.bezelStyle = .circular
        button.isBordered = false
        button.wantsLayer = true
        button.target = self
        button.action = #selector(toggle)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)

        // Matches the inset AppKit uses for a menu item's text, so the field
        // lines up with "Refresh" below rather than floating.
        let inset: CGFloat = 14

        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            field.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            field.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -12),

            projectDot.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            projectDot.centerYAnchor.constraint(equalTo: projectLabel.centerYAnchor),
            projectDot.widthAnchor.constraint(equalToConstant: 7),
            projectDot.heightAnchor.constraint(equalToConstant: 7),

            projectLabel.leadingAnchor.constraint(equalTo: projectDot.trailingAnchor, constant: 6),
            projectLabel.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 7),
            projectLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -11),

            billableButton.leadingAnchor.constraint(equalTo: projectLabel.trailingAnchor, constant: 7),
            billableButton.centerYAnchor.constraint(equalTo: projectLabel.centerYAnchor),
            billableButton.widthAnchor.constraint(equalToConstant: 15),
            billableButton.heightAnchor.constraint(equalToConstant: 15),

            clock.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            clock.centerYAnchor.constraint(equalTo: projectLabel.centerYAnchor),

            button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            button.centerYAnchor.constraint(equalTo: centerYAnchor),
            button.widthAnchor.constraint(equalToConstant: 26),
            button.heightAnchor.constraint(equalToConstant: 26),
        ])
    }

    @MainActor
    func update() {
        guard let model else { return }
        let running = model.status.running

        field.isEnabled = !running
        field.stringValue = running ? (model.status.description ?? "") : model.draftDescription

        let project = running
            ? model.projects.first { $0.id == model.status.projectID }
            : model.draftProject
        projectLabel.stringValue = project?.name ?? "No Project"
        projectDot.layer?.backgroundColor =
            (NSColor(hex: project?.color ?? "") ?? .tertiaryLabelColor).cgColor

        billableButton.state = (running ? (model.status.billable ?? false) : model.draftBillable) ? .on : .off
        billableButton.isEnabled = !running
        billableButton.contentTintColor = billableButton.state == .on ? .controlAccentColor : .secondaryLabelColor

        let symbol = running ? "stop.fill" : "play.fill"
        let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: running ? "Stop" : "Start")?
            .withSymbolConfiguration(config)
        button.contentTintColor = .white
        button.layer?.cornerRadius = 13
        button.layer?.backgroundColor = (running ? NSColor.systemRed : NSColor.controlAccentColor).cgColor
        button.isEnabled = !model.isBusy

        updateClock()
    }

    @MainActor
    private func updateClock() {
        guard let model else { return }
        clock.stringValue = TimerModel.format(model.elapsed)
        clock.textColor = model.status.running ? .labelColor : .tertiaryLabelColor
    }

    @objc private func submit() {
        model?.draftDescription = field.stringValue
        Task { await model?.toggle() }
    }

    @objc private func toggle() {
        model?.draftDescription = field.stringValue
        Task { await model?.toggle() }
    }

    @objc private func toggleBillable() {
        model?.draftBillable = billableButton.state == .on
        update()
    }
}

extension NSColor {
    /// Parses solidtime's `#rrggbb` project colors.
    convenience init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let number = UInt32(value, radix: 16) else { return nil }

        self.init(
            srgbRed: CGFloat((number >> 16) & 0xFF) / 255,
            green: CGFloat((number >> 8) & 0xFF) / 255,
            blue: CGFloat(number & 0xFF) / 255,
            alpha: 1
        )
    }

    /// A filled dot for a menu item image, the way native menus show colors.
    static func dotImage(hex: String, diameter: CGFloat = 9) -> NSImage {
        let color = NSColor(hex: hex) ?? .tertiaryLabelColor
        let image = NSImage(size: NSSize(width: diameter, height: diameter))
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: diameter, height: diameter)).fill()
        image.unlockFocus()
        return image
    }
}
