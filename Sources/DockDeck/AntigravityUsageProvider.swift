import Foundation

/// Parses the JSON that `agy usage --json` prints.
enum AntigravityUsageParser {
    static let signInMessage =
        "Antigravity sign-in required. Run agy in a terminal to sign in, then refresh."

    private struct Output: Decodable {
        struct Command: Decodable { let data: Payload? }
        struct Payload: Decodable { let groups: [Group]? }
        struct Group: Decodable { let buckets: [Bucket]? }
        struct Bucket: Decodable {
            let id: String?
            let window: String?
            let remainingFraction: Double?
            let resetTime: String?

            enum CodingKeys: String, CodingKey {
                case id, window
                case remainingFraction = "remaining_fraction"
                case resetTime = "reset_time"
            }
        }

        let status: String?
        let error: String?
        let command: Command?
    }

    private static let durations = ["5h": 300, "weekly": 10_080]

    static func parse(_ data: Data, now: Date = Date())
        -> Result<UsageProviderSnapshot, UsageProviderError>
    {
        guard let output = try? JSONDecoder().decode(Output.self, from: data) else {
            return .failure(.invalidResponse("Antigravity /usage returned an unexpected format"))
        }
        guard output.status == "SUCCESS" else {
            let message = String((output.error ?? "unknown error").prefix(200))
            let lowered = message.lowercased()
            let needsSignIn = ["authenticat", "sign in", "sign-in", "log in", "login"]
                .contains { lowered.contains($0) }
            return .failure(
                needsSignIn
                    ? .authenticationRequired(signInMessage)
                    : .transport("Antigravity /usage failed: \(message)"))
        }

        let formatter = ISO8601DateFormatter()
        var primary: [UsageWindow] = []
        var secondary: [UsageWindow] = []
        for (groupIndex, group) in (output.command?.data?.groups ?? []).enumerated() {
            for bucket in group.buckets ?? [] {
                guard let fraction = bucket.remainingFraction, fraction.isFinite,
                    let minutes = bucket.window.flatMap({ durations[$0] })
                else { continue }
                let remaining = min(max(fraction, 0), 1)
                // Later groups (third-party models) only earn a meter once they are used.
                if groupIndex > 0, remaining >= 1 { continue }
                // An untouched bucket reports a rolling "now + window" reset, or the epoch.
                let resetsAt = remaining < 1
                    ? bucket.resetTime.flatMap(formatter.date(from:)).flatMap { $0 > now ? $0 : nil }
                    : nil
                var window = UsageWindow(
                    durationMinutes: minutes, usedPercent: (1 - remaining) * 100,
                    resetsAt: resetsAt)
                if groupIndex > 0 {
                    let prefix = bucket.id?.split(separator: "-").first.map {
                        $0.prefix(6).uppercased()
                    } ?? "G\(groupIndex + 1)"
                    window = UsageWindow(
                        durationMinutes: minutes, usedPercent: window.usedPercent,
                        resetsAt: resetsAt, customLabel: "\(prefix) \(window.label)")
                }
                guard !(primary + secondary).contains(where: { $0.id == window.id }) else {
                    continue
                }
                if groupIndex > 0 { secondary.append(window) } else { primary.append(window) }
            }
        }
        // Match the other providers' 5h-then-7d order; the panel shows three meters, so the
        // tightest third-party bucket goes first.
        let windows = primary.sorted { $0.durationMinutes < $1.durationMinutes }
            + secondary.sorted { $0.usedPercent > $1.usedPercent }
        guard !windows.isEmpty else {
            return .failure(.invalidResponse("Antigravity /usage returned no usage windows"))
        }
        return .success(
            UsageProviderSnapshot(
                windows: windows, freshness: .live, detail: "Antigravity /usage",
                observedAt: now))
    }
}

/// Runs the installed, unmodified Antigravity quota command. DockDeck never reads
/// Antigravity credentials and never calls Google endpoints itself.
struct AntigravityUsageCommandProvider {
    static let defaultTimeout: TimeInterval = 30

    var executableURL: URL?
    var probeDirectory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DockDeck", isDirectory: true)
        .appendingPathComponent("AntigravityProbe", isDirectory: true)
    var timeout = defaultTimeout

    static func locate(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL? {
        ExecutableLocator.locate(
            name: "agy", overrideKey: "DOCKDECK_ANTIGRAVITY_PATH",
            preferredPaths: [
                "/opt/homebrew/bin/agy", "/usr/local/bin/agy",
                "\(homeDirectory.path)/.local/bin/agy",
            ],
            environment: environment)
    }

    func read(now: Date = Date(), cancellation: Progress? = nil)
        -> Result<UsageProviderSnapshot, UsageProviderError>
    {
        guard let executableURL = executableURL ?? Self.locate() else {
            return .failure(.antigravityExecutableNotFound)
        }
        do {
            // An empty private directory keeps project rules, hooks, and MCP servers out of the run.
            try FileManager.default.createDirectory(
                at: probeDirectory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            // Print mode can launch browser OAuth even with no terminal attached.
            // Older CLIs must never interpret "usage" as an interactive prompt.
            let environment = ["AGY_CLI_DISABLE_AUTO_UPDATE": "true"]
            let version = try BoundedProcessRunner.run(
                executableURL: executableURL, arguments: ["--version"],
                currentDirectoryURL: probeDirectory, environmentAdditions: environment,
                timeout: min(timeout, 3), maximumOutputBytes: 4_096,
                cancellation: cancellation)
            guard let installed = CLIVersion(
                String(decoding: version, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
                installed >= CLIVersion("1.5.22")!
            else { return .failure(.antigravityUpdateRequired) }

            // Standalone usage can exit 1 with only a plain-text diagnostic. Never
            // put raw stderr (which may include account or network details) in the UI.
            var requiresSignIn = false
            let data = try BoundedProcessRunner.run(
                executableURL: executableURL, arguments: ["usage", "--json"],
                currentDirectoryURL: probeDirectory, environmentAdditions: environment,
                timeout: timeout,
                maximumOutputBytes: 262_144,
                allowedExitStatuses: [0, 1],
                onNonZeroExitStderr: { error in
                    requiresSignIn = String(decoding: error, as: UTF8.self)
                        .localizedCaseInsensitiveContains("please sign in to view account usage")
                },
                cancellation: cancellation)
            if requiresSignIn {
                return .failure(.authenticationRequired(AntigravityUsageParser.signInMessage))
            }
            guard !data.isEmpty else {
                return .failure(.transport("Antigravity /usage returned no data"))
            }
            return AntigravityUsageParser.parse(data, now: now)
        } catch let error as BoundedProcessError {
            let reason: String
            switch error {
            case .launchFailed: reason = "could not start"
            case .timedOut: reason = "timed out"
            case .cancelled: reason = "was cancelled"
            case .outputTooLarge: reason = "returned too much output"
            case .nonZeroExit(let status): reason = "exited with status \(status)"
            }
            return .failure(.transport("Antigravity /usage \(reason)"))
        } catch {
            return .failure(.transport("Could not prepare the Antigravity probe directory"))
        }
    }
}
