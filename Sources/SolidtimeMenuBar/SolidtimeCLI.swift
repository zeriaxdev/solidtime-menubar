import Foundation

/// Errors surfaced to the UI. Anything the user can fix gets its own case so the
/// menu can say what to do rather than dumping a stderr blob.
enum CLIError: LocalizedError {
    case binaryNotFound
    case outdated
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return "solidtime not found — brew install zeriaxdev/tap/solidtime"
        case .outdated:
            return "solidtime is out of date — brew upgrade zeriaxdev/tap/solidtime"
        case .failed(let message):
            return message
        }
    }
}

struct TimerStatus: Decodable {
    var running = false
    var id: String?
    var description: String?
    var project: String?
    var projectID: String?
    var color: String?
    var billable: Bool?
    var start: Date?

    enum CodingKeys: String, CodingKey {
        case running, id, description, project, billable, start, color
        case projectID = "project_id"
    }

    /// What to show as the entry's name, mirroring the CLI's own precedence.
    var label: String {
        if let description, !description.isEmpty { return description }
        if let project, !project.isEmpty { return project }
        return "Untitled"
    }
}

struct ProjectSummary: Decodable, Identifiable, Hashable {
    var id: String
    var name: String
    var color: String
    var isBillable: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, color
        case isBillable = "is_billable"
    }
}

struct Totals: Decodable {
    var hours: Double = 0
    var amount: Double = 0
}

/// One `solidtime snapshot` document: everything the menu needs, from a single
/// process with its API calls issued concurrently.
struct Snapshot: Decodable {
    var status = TimerStatus()
    var projects: [ProjectSummary] = []
    var today = Totals()
    var week = Totals()
    var currency = ""
    var errors: [String]?
}

/// Wraps the `solidtime` binary. A GUI app does not inherit the shell's PATH,
/// so the binary is looked up in the places Homebrew and Go install it.
enum SolidtimeCLI {
    static let searchPaths = [
        "/opt/homebrew/bin/solidtime",
        "/usr/local/bin/solidtime",
        NSHomeDirectory() + "/.local/bin/solidtime",
        NSHomeDirectory() + "/go/bin/solidtime",
    ]

    /// An explicit override, for a binary in an unusual place.
    static var overridePath: String? {
        UserDefaults.standard.string(forKey: "solidtimeBinaryPath")
    }

    static func locate() -> String? {
        if let overridePath, FileManager.default.isExecutableFile(atPath: overridePath) {
            return overridePath
        }
        return searchPaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    @discardableResult
    static func run(_ arguments: [String]) throws -> String {
        guard let binary = locate() else { throw CLIError.binaryNotFound }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        try process.run()
        // Read before waiting: a full pipe buffer would deadlock the child.
        let outputData = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8) ?? "solidtime exited \(process.terminationStatus)"
            // A CLI predating a command this app relies on reports it this way.
            if message.contains("unknown command") {
                throw CLIError.outdated
            }
            throw CLIError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return String(data: outputData, encoding: .utf8) ?? ""
    }

    static func snapshot() throws -> Snapshot {
        let json = try run(["snapshot"])
        guard let data = json.data(using: .utf8) else { return Snapshot() }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = ISO8601DateFormatter().date(from: text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "unexpected timestamp \(text)"
                )
            }
            return date
        }
        return try decoder.decode(Snapshot.self, from: data)
    }

    static func start(project: ProjectSummary?, description: String, billable: Bool) throws {
        var arguments = ["start", "--force"]
        if let project {
            arguments += ["--project", project.name]
        }
        if billable {
            arguments.append("--billable")
        }
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            arguments.append(trimmed)
        }
        try run(arguments)
    }

    static func stop() throws {
        try run(["stop"])
    }
}
