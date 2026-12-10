import Combine
import Foundation

struct DockerConfiguration: Codable, Equatable {
    static let refreshIntervals: [TimeInterval] = [5, 10, 30]
    static let defaultRefreshInterval: TimeInterval = 10

    var refreshInterval: TimeInterval

    init(refreshInterval: TimeInterval = Self.defaultRefreshInterval) {
        self.refreshInterval =
            Self.refreshIntervals.nearest(to: refreshInterval) ?? Self.defaultRefreshInterval
    }

    func normalized() -> Self { Self(refreshInterval: refreshInterval) }
}
struct DockerContainerMetric: Equatable, Identifiable {
    let id: String
    let name: String
    let cpuPercent: Double
    let memoryBytes: Double
}

struct DockerSnapshot: Equatable {
    let runningCount: Int
    let stoppedCount: Int
    let unhealthyCount: Int
    let cpuPercent: Double?
    let memoryBytes: Double?
    let observedAt: Date
    var containers: [DockerContainerMetric] = []
}

enum DockerStatus: Equatable {
    case loading
    case ready
    case unavailable(String)
}

enum DockerError: LocalizedError {
    case cliUnavailable
    case daemonUnavailable
    case localSocketRequired
    case invalidOutput

    var errorDescription: String? {
        switch self {
        case .cliUnavailable: "Docker CLI not found"
        case .daemonUnavailable: "Docker daemon is not running"
        case .localSocketRequired: "Select a Docker context with a local Unix socket"
        case .invalidOutput: "Docker returned an invalid response"
        }
    }
}

enum DockerOutputParser {
    private struct Container: Decodable {
        let state: String
        let status: String

        private enum CodingKeys: String, CodingKey {
            case state = "State"
            case status = "Status"
        }
    }

    private struct Stats: Decodable {
        let id: String?
        let name: String?
        let cpuPercent: String
        let memoryUsage: String

        private enum CodingKeys: String, CodingKey {
            case id = "ID"
            case name = "Name"
            case cpuPercent = "CPUPerc"
            case memoryUsage = "MemUsage"
        }
    }

    static func parseContainers(_ data: Data) throws -> (running: Int, stopped: Int, unhealthy: Int) {
        let containers: [Container] = try decodeLines(data)
        let running = containers.filter { $0.state.lowercased() == "running" }.count
        let unhealthy = containers.filter { $0.status.lowercased().contains("unhealthy") }.count
        return (running, max(containers.count - running, 0), unhealthy)
    }

    static func parseStats(_ data: Data) throws -> (
        cpuPercent: Double, memoryBytes: Double, containers: [DockerContainerMetric]
    ) {
        let stats: [Stats] = try decodeLines(data)
        var cpu = 0.0
        var memory = 0.0
        var containers: [DockerContainerMetric] = []
        var seen: Set<String> = []
        for (index, item) in stats.enumerated() {
            guard let cpuValue = percent(item.cpuPercent),
                let memoryValue = bytes(String(item.memoryUsage.split(separator: "/").first ?? ""))
            else { throw DockerError.invalidOutput }
            let nextCPU = cpu + cpuValue
            let nextMemory = memory + memoryValue
            guard nextCPU.isFinite, nextCPU < Double(Int.max), nextMemory.isFinite,
                nextMemory < Double(Int64.max)
            else { throw DockerError.invalidOutput }
            cpu = nextCPU
            memory = nextMemory
            let id = String((item.id ?? item.name ?? "container-\(index)").prefix(128))
            if seen.insert(id).inserted {
                let name = String((item.name ?? item.id ?? "Container \(index + 1)")
                    .replacingOccurrences(of: "\n", with: " ").prefix(128))
                containers.append(DockerContainerMetric(
                    id: id, name: name, cpuPercent: cpuValue, memoryBytes: memoryValue))
            }
        }
        containers.sort {
            $0.cpuPercent == $1.cpuPercent ? $0.name < $1.name : $0.cpuPercent > $1.cpuPercent
        }
        return (cpu, memory, Array(containers.prefix(50)))
    }

    private static func decodeLines<Value: Decodable>(_ data: Data) throws -> [Value] {
        let lines = data.split(whereSeparator: { $0 == 0x0A || $0 == 0x0D })
        do {
            return try lines.map { try JSONDecoder().decode(Value.self, from: Data($0)) }
        } catch {
            throw DockerError.invalidOutput
        }
    }

    private static func percent(_ value: String) -> Double? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasSuffix("%"), let result = Double(value.dropLast()),
            result.isFinite, result >= 0
        else { return nil }
        return result
    }

    static func bytes(_ value: String) -> Double? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let unitIndex = value.firstIndex(where: { $0.isLetter }),
            let amount = Double(value[..<unitIndex]), amount.isFinite, amount >= 0
        else { return nil }
        let unit = value[unitIndex...].lowercased()
        let multiplier: Double
        switch unit {
        case "b": multiplier = 1
        case "kb": multiplier = 1_000
        case "kib": multiplier = 1_024
        case "mb": multiplier = 1_000_000
        case "mib": multiplier = 1_048_576
        case "gb": multiplier = 1_000_000_000
        case "gib": multiplier = 1_073_741_824
        case "tb": multiplier = 1_000_000_000_000
        case "tib": multiplier = 1_099_511_627_776
        default: return nil
        }
        let result = amount * multiplier
        guard result.isFinite, result < Double(Int64.max) else { return nil }
        return result
    }
}

enum DockerBinaryLocator {
    static func locate(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        ExecutableLocator.locate(
            name: "docker", overrideKey: "DOCKDECK_DOCKER_PATH",
            preferredPaths: [
                "/opt/homebrew/bin/docker", "/usr/local/bin/docker",
                "/Applications/Docker.app/Contents/Resources/bin/docker",
            ],
            environment: environment)
    }
}

protocol DockerReading {
    func read(now: Date, cancellation: Progress?) throws -> DockerSnapshot
}

struct DockerClient: DockerReading {
    var environment = ProcessInfo.processInfo.environment

    func read(now: Date, cancellation: Progress? = nil) throws -> DockerSnapshot {
        guard let docker = DockerBinaryLocator.locate(environment: environment) else {
            throw DockerError.cliUnavailable
        }
        let home = URL(fileURLWithPath: environment["HOME"] ?? NSHomeDirectory(), isDirectory: true)
        let cliEnvironment = [
            "HOME": home.path, "PATH": "/usr/bin:/bin", "NO_COLOR": "1",
            "DOCKER_CLI_HINTS": "false", "OTEL_SDK_DISABLED": "true",
        ]
        var contextEnvironment = cliEnvironment
        for key in ["DOCKER_CONFIG", "DOCKER_CONTEXT", "DOCKER_HOST"] {
            contextEnvironment[key] = environment[key]
        }

        // Inspect reads local CLI metadata. Pin both daemon queries to that exact socket
        // so a context change between inspection and launch cannot redirect either one.
        guard let metadata = try? BoundedProcessRunner.run(
            executableURL: docker, arguments: ["context", "inspect", "--format", "{{.Endpoints.docker.Host}}"],
            currentDirectoryURL: home, environment: contextEnvironment,
            timeout: 5, maximumOutputBytes: 4096, cancellation: cancellation, diagnosticSource: .docker),
            var endpoint = String(data: metadata, encoding: .utf8)
        else { throw DockerError.daemonUnavailable }
        if endpoint.hasSuffix("\n") { endpoint.removeLast() }
        guard endpoint.hasPrefix("unix:///"), endpoint.count > "unix:///".count,
            !endpoint.hasPrefix("unix:////"),
            !endpoint.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw DockerError.localSocketRequired }

        // /var/empty is the system-owned empty directory on macOS. No saved context or
        // custom HTTP headers belong in a read-only query against an explicit socket.
        let connection = ["--config", "/var/empty", "--host", endpoint]
        func query(_ arguments: [String]) throws -> Data {
            try BoundedProcessRunner.run(
                executableURL: docker, arguments: connection + arguments,
                currentDirectoryURL: home, environment: cliEnvironment,
                timeout: 5, cancellation: cancellation, diagnosticSource: .docker)
        }

        let containersData: Data
        do {
            containersData = try query(["ps", "-a", "--format", "{{json .}}"])
        } catch {
            throw DockerError.daemonUnavailable
        }
        let counts = try DockerOutputParser.parseContainers(containersData)
        var cpuPercent: Double? = counts.running == 0 ? 0 : nil
        var memoryBytes: Double? = counts.running == 0 ? 0 : nil
        var containers: [DockerContainerMetric] = []
        if counts.running > 0,
            let statsData = try? query(["stats", "--no-stream", "--format", "{{json .}}"]),
            let stats = try? DockerOutputParser.parseStats(statsData)
        {
            cpuPercent = stats.cpuPercent
            memoryBytes = stats.memoryBytes
            containers = stats.containers
        }
        return DockerSnapshot(
            runningCount: counts.running,
            stoppedCount: counts.stopped,
            unhealthyCount: counts.unhealthy,
            cpuPercent: cpuPercent,
            memoryBytes: memoryBytes,
            observedAt: now, containers: containers)
    }
}

final class DockerStore: ObservableObject {
    @Published private(set) var snapshot: DockerSnapshot?
    @Published private(set) var status: DockerStatus

    private var configuration: DockerConfiguration
    private let reader: DockerReading
    private let queue: DispatchQueue
    var nextRefreshAt: Date? { timer?.fireDate }

    private var timer: Timer?
    private var isRunning = false
    private var requestID: UUID?
    private var cancellation: Progress?
    private var generation = 0
    private var refreshCadence = ModuleRefreshCadence(backgroundMultiplier: 4)

    init(
        configuration: DockerConfiguration = PanelSettings.dockerConfiguration,
        reader: DockerReading = DockerClient(),
        queue: DispatchQueue = DispatchQueue(label: "DockDeck.Docker", qos: .utility),
        initialSnapshot: DockerSnapshot? = nil
    ) {
        self.configuration = configuration.normalized()
        self.reader = reader
        self.queue = queue
        snapshot = initialSnapshot
        status = initialSnapshot == nil ? .loading : .ready
    }

    deinit { timer?.invalidate(); cancellation?.cancel() }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        refresh()
        scheduleTimer()
    }

    func stop() {
        guard isRunning || timer != nil else { return }
        isRunning = false
        generation += 1
        cancellation?.cancel()
        timer?.invalidate()
        timer = nil
    }

    func updateConfiguration(_ configuration: DockerConfiguration) {
        let configuration = configuration.normalized()
        guard self.configuration != configuration else { return }
        self.configuration = configuration
        generation += 1
        cancellation?.cancel()
        guard isRunning else { return }
        scheduleTimer()
        refresh()
    }

    func setRuntimeActivity(
        _ activity: ModuleRuntimeActivity, lowPowerMode: Bool
    ) {
        guard refreshCadence.update(activity: activity, lowPowerMode: lowPowerMode),
            isRunning
        else { return }
        scheduleTimer(preservingElapsed: true)
    }

    func refresh() {
        guard isRunning, requestID == nil else { return }
        let requestID = UUID()
        let generation = generation
        self.requestID = requestID
        let cancellation = Progress(totalUnitCount: 1)
        self.cancellation = cancellation
        let reader = reader
        if snapshot == nil { status = .loading }
        queue.async { [weak self] in
            let result = Result { try reader.read(now: Date(), cancellation: cancellation) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requestID == requestID else { return }
                self.requestID = nil
                self.cancellation = nil
                guard self.isRunning else { return }
                guard self.generation == generation else {
                    self.refresh()
                    return
                }
                switch result {
                case .success(let snapshot):
                    self.snapshot = snapshot
                    self.status = .ready
                case .failure(let error):
                    self.status = .unavailable(
                        (error as? LocalizedError)?.errorDescription
                            ?? "Docker is unavailable")
                }
            }
        }
    }

    private func scheduleTimer(preservingElapsed: Bool = false) {
        guard isRunning else {
            timer?.invalidate()
            timer = nil
            return
        }
        let interval = refreshCadence.effectiveInterval(
            configuredInterval: configuration.refreshInterval)
        timer = .moduleRefreshTimer(
            interval: interval, replacing: timer, preservingElapsed: preservingElapsed) { [weak self] in self?.refresh() }
    }
}
