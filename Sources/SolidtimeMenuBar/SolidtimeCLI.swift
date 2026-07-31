import Foundation

/// Errors surfaced to the UI. Anything the user can fix gets its own case so the
/// menu can say what to do rather than dumping a stderr blob.
enum CLIError: LocalizedError {
    case binaryNotFound
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return "solidtime not found. Install it with: brew install zeriaxdev/tap/solidtime"
        case .failed(let message):
            return message
        }
    }
}

struct TimerStatus: Decodable {
    var running: Bool
    var id: String?
    var description: String?
    var project: String?
    var projectID: String?
    var color: String?
    var billable: Bool?
    var start: Date?
    var seconds: Int?

    enum CodingKeys: String, CodingKey {
        case running, id, description, project, billable, start, seconds
        case projectID = "project_id"
        case color
    }

    /// What to show as the entry's name, mirroring the CLI's own precedence.
    var label: String {
        if let description, !description.isEmpty { return description }
        if let project, !project.isEmpty { return project }
        return "Untitled"
    }

    static let idle = TimerStatus(running: false)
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

/// Totals for a period, parsed from `--format plain --total`.
struct Totals {
    var hours: Double
    var amount: Double

    static let zero = Totals(hours: 0, amount: 0)
}

/// Wraps the `solidtime` binary. A GUI app does not inherit the shell's PATH,
/// so the binary is looked up in the places Homebrew and Go install it.
struct SolidtimeCLI {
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
            throw CLIError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return String(data: outputData, encoding: .utf8) ?? ""
    }

    static func status() throws -> TimerStatus {
        let json = try run(["status", "--json"])
        guard let data = json.data(using: .utf8) else { return .idle }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            guard let date = formatter.date(from: text) else {
                throw DecodingError.dataCorruptedError(
                    in: try decoder.singleValueContainer(),
                    debugDescription: "unexpected timestamp \(text)"
                )
            }
            return date
        }
        return try decoder.decode(TimerStatus.self, from: data)
    }

    static func projects() throws -> [ProjectSummary] {
        let json = try run(["projects", "--json"])
        guard let data = json.data(using: .utf8) else { return [] }
        return try JSONDecoder().decode([ProjectSummary].self, from: data)
    }

    /// `--total --format plain` emits one line: label, hours, and amount when
    /// there is money to show. A period with no entries prints nothing.
    static func totals(period: String) throws -> Totals {
        let output = try run([period, "--total", "--format", "plain"])
        let fields = output
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\t", omittingEmptySubsequences: false)
        guard fields.count >= 2 else { return .zero }

        return Totals(
            hours: Double(fields[1]) ?? 0,
            amount: fields.count >= 3 ? (Double(fields[2]) ?? 0) : 0
        )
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
