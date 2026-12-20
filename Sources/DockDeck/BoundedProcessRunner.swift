import Darwin
import Foundation

enum BoundedProcessError: Error, Equatable {
    case launchFailed
    case timedOut
    case cancelled
    case outputTooLarge
    case nonZeroExit(Int32)
}

enum BoundedProcessRunner {
    static let defaultMaximumOutputBytes = 1_048_576

    static func run(
        executableURL: URL,
        arguments: [String],
        currentDirectoryURL: URL? = nil,
        environment: [String: String]? = nil,
        environmentAdditions: [String: String] = [:],
        timeout: TimeInterval = 8,
        maximumOutputBytes: Int = defaultMaximumOutputBytes,
        allowedExitStatuses: Set<Int32> = [0],
        onNonZeroExitStderr: ((Data) -> Void)? = nil,
        cancellation: Progress? = nil,
        diagnosticSource: ProcessDiagnosticSource = .other,
        lifetime: BoundedProcessLifetime = .shared
    ) throws -> Data {
        let started = ProcessInfo.processInfo.systemUptime
        var failure: BoundedProcessError? = .launchFailed
        defer {
            ProcessDiagnostics.shared.record(source: diagnosticSource,
                duration: ProcessInfo.processInfo.systemUptime - started, failure: failure)
        }
        guard cancellation?.isCancelled != true else {
            failure = .cancelled
            throw BoundedProcessError.cancelled
        }
        let wake = DispatchSemaphore(value: 0)
        cancellation?.cancellationHandler = { wake.signal() }
        defer { cancellation?.cancellationHandler = nil }
        let process = Process()
        guard lifetime.register(process) else {
            failure = .cancelled
            throw BoundedProcessError.cancelled
        }
        defer { lifetime.remove(process) }
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.executableURL = executableURL
        process.arguments = arguments
        process.currentDirectoryURL = currentDirectoryURL
        var resolvedEnvironment = environment ?? ProcessInfo.processInfo.environment
        environmentAdditions.forEach { resolvedEnvironment[$0.key] = $0.value }
        process.environment = resolvedEnvironment
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        let capture = BoundedProcessCapture(
            limit: maximumOutputBytes, captureStderr: onNonZeroExitStderr != nil)
        let collector = BoundedProcessCollector(
            outputHandle: outputPipe.fileHandleForReading,
            errorHandle: errorPipe.fileHandleForReading,
            capture: capture,
            onLimitExceeded: { wake.signal() })

        process.terminationHandler = { _ in
            wake.signal()
        }
        do {
            try process.run()
        } catch {
            outputPipe.fileHandleForWriting.closeFile()
            errorPipe.fileHandleForWriting.closeFile()
            collector.finish()
            throw BoundedProcessError.launchFailed
        }
        let groupID = OwnedProcessCleanup.groupID(for: process)
        lifetime.didLaunch(process, groupID: groupID)
        outputPipe.fileHandleForWriting.closeFile()
        errorPipe.fileHandleForWriting.closeFile()

        let waitResult = cancellation?.isCancelled == true
            ? DispatchTimeoutResult.success : wake.wait(timeout: .now() + max(timeout, 0.1))
        if cancellation?.isCancelled == true || lifetime.isShuttingDown {
            failure = .cancelled
        } else if capture.exceededLimit {
            failure = .outputTooLarge
        } else if waitResult == .timedOut {
            failure = .timedOut
        } else {
            failure = nil
        }
        if failure != nil { OwnedProcessCleanup.stop(process, groupID: groupID) }
        collector.finish()
        if let failure { throw failure }
        if capture.exceededLimit {
            failure = .outputTooLarge
            throw BoundedProcessError.outputTooLarge
        }
        if process.terminationStatus != 0 {
            onNonZeroExitStderr?(capture.standardError)
        }
        guard allowedExitStatuses.contains(process.terminationStatus) else {
            failure = .nonZeroExit(process.terminationStatus)
            throw BoundedProcessError.nonZeroExit(process.terminationStatus)
        }
        return capture.output
    }
}

enum OwnedProcessCleanup {
    // Foundation normally gives each child its own process group. Verify ownership
    // while the leader is alive; never signal DockDeck's group or a detached daemon.
    static func groupID(for process: Process) -> pid_t? {
        let pid = process.processIdentifier
        return pid > 1 && getpgid(pid) == pid && pid != getpgrp() ? pid : nil
    }

    static func signal(_ signal: Int32, process: Process, groupID: pid_t?) {
        if let groupID {
            kill(-groupID, signal)
        } else if process.isRunning {
            kill(process.processIdentifier, signal)
        }
    }

    static func stop(_ process: Process, groupID: pid_t?) {
        let started = ProcessInfo.processInfo.systemUptime
        signal(SIGTERM, process: process, groupID: groupID)
        while isRunning(process, groupID: groupID),
            ProcessInfo.processInfo.systemUptime - started < 1 {
            Thread.sleep(forTimeInterval: 0.01)
        }
        signal(SIGKILL, process: process, groupID: groupID)
        while isRunning(process, groupID: groupID),
            ProcessInfo.processInfo.systemUptime - started < 2 {
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    private static func isRunning(_ process: Process, groupID: pid_t?) -> Bool {
        process.isRunning || groupID.map { kill(-$0, 0) == 0 } == true
    }
}

// App termination must wait for owned commands; Progress handlers are asynchronous.
final class BoundedProcessLifetime {
    static let shared = BoundedProcessLifetime()
    private let lock = NSLock()
    private var stopping = false
    private var processes: [ObjectIdentifier: (process: Process, groupID: pid_t?)] = [:]
    private var operations: Set<UUID> = []
    var isShuttingDown: Bool { lock.withLock { stopping } }

    func register(_ process: Process) -> Bool {
        lock.withLock {
            guard !stopping else { return false }
            processes[ObjectIdentifier(process)] = (process, nil)
            return true
        }
    }

    func didLaunch(_ process: Process, groupID: pid_t?) {
        lock.withLock { processes[ObjectIdentifier(process)]?.groupID = groupID }
    }

    func remove(_ process: Process) { _ = lock.withLock { processes.removeValue(forKey: ObjectIdentifier(process)) } }

    // Readers such as Claude own their process cleanup on a worker thread.
    func register(operation: UUID) -> Bool {
        lock.withLock {
            guard !stopping else { return false }
            operations.insert(operation)
            return true
        }
    }

    func remove(operation: UUID) { _ = lock.withLock { operations.remove(operation) } }

    func shutdown() {
        lock.withLock { stopping = true }
        var signalled: Set<ObjectIdentifier> = []
        let started = ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime - started < 2 {
            let (active, hasOperations) = lock.withLock { (Array(processes.values), !operations.isEmpty) }
            if active.isEmpty, !hasOperations { return }
            for entry in active {
                if ProcessInfo.processInfo.systemUptime - started >= 1 {
                    OwnedProcessCleanup.signal(SIGKILL, process: entry.process, groupID: entry.groupID)
                } else if entry.process.isRunning,
                    signalled.insert(ObjectIdentifier(entry.process)).inserted {
                    OwnedProcessCleanup.signal(SIGTERM, process: entry.process, groupID: entry.groupID)
                }
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }
}

private final class BoundedProcessCapture {
    private let lock = NSLock()
    private let limit: Int
    private var storedOutput = Data()
    private var storedError: Data?
    private var storedByteCount = 0
    private var didExceedLimit = false

    var output: Data { lock.withLock { storedOutput } }
    var standardError: Data { lock.withLock { storedError ?? Data() } }
    var exceededLimit: Bool { lock.withLock { didExceedLimit } }

    init(limit: Int, captureStderr: Bool) {
        self.limit = max(limit, 0)
        if captureStderr { storedError = Data() }
    }

    func appendOutput(_ data: Data) -> Bool {
        append(data, capturesOutput: true)
    }

    func appendError(_ data: Data) -> Bool {
        append(data, capturesOutput: false)
    }

    private func append(_ data: Data, capturesOutput: Bool) -> Bool {
        lock.withLock {
            guard !data.isEmpty else { return false }
            let wasWithinLimit = !didExceedLimit
            let remaining = max(limit - storedByteCount, 0)
            if capturesOutput {
                storedOutput.append(data.prefix(remaining))
            } else {
                storedError?.append(data.prefix(remaining))
            }
            storedByteCount += min(data.count, remaining)
            if data.count > remaining { didExceedLimit = true }
            return wasWithinLimit && didExceedLimit
        }
    }
}

private final class BoundedProcessCollector {
    private struct Reader {
        let handle: FileHandle
        let capturesOutput: Bool
        let source: DispatchSourceRead
    }

    private let queue = DispatchQueue(label: "DockDeck.BoundedProcessCollector")
    private let cancellationGroup = DispatchGroup()
    private let capture: BoundedProcessCapture
    private let onLimitExceeded: () -> Void
    private let lock = NSLock()
    private var readers: [Reader] = []
    private var finished = false

    init(
        outputHandle: FileHandle,
        errorHandle: FileHandle,
        capture: BoundedProcessCapture,
        onLimitExceeded: @escaping () -> Void
    ) {
        self.capture = capture
        self.onLimitExceeded = onLimitExceeded
        readers = [(outputHandle, true), (errorHandle, false)].map { handle, capturesOutput in
            let descriptor = handle.fileDescriptor
            let flags = fcntl(descriptor, F_GETFL)
            if flags >= 0 { _ = fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) }
            let source = DispatchSource.makeReadSource(
                fileDescriptor: descriptor, queue: queue)
            cancellationGroup.enter()
            source.setEventHandler { [weak self] in
                guard let self else { return }
                if self.drain(descriptor, capturesOutput: capturesOutput) {
                    self.readers.first { $0.handle.fileDescriptor == descriptor }?.source.cancel()
                }
            }
            source.setCancelHandler { [cancellationGroup] in cancellationGroup.leave() }
            source.resume()
            return Reader(
                handle: handle, capturesOutput: capturesOutput, source: source)
        }
    }

    func finish() {
        let shouldFinish = lock.withLock { () -> Bool in
            guard !finished else { return false }
            finished = true
            return true
        }
        guard shouldFinish else { return }
        queue.sync {
            for reader in readers {
                _ = drain(reader.handle.fileDescriptor, capturesOutput: reader.capturesOutput)
                reader.source.cancel()
            }
        }
        _ = cancellationGroup.wait(timeout: .now() + 1)
        readers.forEach { try? $0.handle.close() }
    }

    // EOF remains readable until its dispatch source is cancelled.
    private func drain(_ descriptor: Int32, capturesOutput: Bool) -> Bool {
        var bytes = [UInt8](repeating: 0, count: 16_384)
        while true {
            let count = Darwin.read(descriptor, &bytes, bytes.count)
            if count > 0 {
                let data = Data(bytes.prefix(count))
                let exceeded = capturesOutput
                    ? capture.appendOutput(data) : capture.appendError(data)
                if exceeded { onLimitExceeded() }
                // A continuous writer must not hold the collector queue past its limit.
                if capture.exceededLimit { return true }
            } else if count == -1, errno == EINTR {
                continue
            } else {
                return count == 0 || (errno != EAGAIN && errno != EWOULDBLOCK)
            }
        }
    }
}
