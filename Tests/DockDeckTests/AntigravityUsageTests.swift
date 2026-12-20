import Cocoa
import SwiftUI
import XCTest

@testable import DockDeck

final class AntigravityUsageTests: XCTestCase {
    // Captured from `agy -p /usage --output-format json` (agy 1.5.17), fractions edited.
    private func usageOutput(geminiFiveHour: Double = 0.7, thirdPartyFiveHour: Double = 1) -> Data {
        Data("""
            {"conversation_id":"","status":"SUCCESS","response":"Gemini Models","duration_seconds":0,
             "num_turns":0,"usage":{"input_tokens":0,"output_tokens":0,"total_tokens":0},
             "command":{"name":"usage","data":{"description":"Plan limits","groups":[
              {"name":"Gemini Models","description":"Models within this group","buckets":[
               {"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly",
                "remaining_fraction":1,"reset_time":"2026-12-03T07:34:19Z"},
               {"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h",
                "remaining_fraction":\(geminiFiveHour),"reset_time":"2026-11-26T12:34:19Z"}]},
              {"name":"Claude and GPT models","description":"Third-party models","buckets":[
               {"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly",
                "remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},
               {"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h",
                "remaining_fraction":\(thirdPartyFiveHour),"reset_time":"2026-11-26T11:00:00Z"}]}]}}}
            """.utf8)
    }

    private let signedOutOutput = Data("""
        {"conversation_id":"","status":"ERROR","response":"",
         "error":"authentication failed or timed out","duration_seconds":0,"num_turns":0,
         "usage":{"input_tokens":0,"output_tokens":0,"total_tokens":0},"finished_reason":"error"}
        """.utf8)

    private let capturedAt = ISO8601DateFormatter().date(from: "2026-11-26T07:34:19Z")!

    // MARK: - Parser

    func testParserOrdersGeminiWindowsAndHidesUnusedThirdPartyBuckets() throws {
        let snapshot = try AntigravityUsageParser.parse(usageOutput(), now: capturedAt).get()

        XCTAssertEqual(snapshot.freshness, .live)
        XCTAssertEqual(snapshot.windows.map(\.label), ["5h", "7d"])
        XCTAssertEqual(snapshot.windows[0].usedPercent, 30, accuracy: 0.001)
        XCTAssertEqual(
            snapshot.windows[0].resetsAt,
            ISO8601DateFormatter().date(from: "2026-11-26T12:34:19Z"))
        // An untouched bucket only reports a rolling "now + window" reset.
        XCTAssertEqual(snapshot.windows[1].usedPercent, 0)
        XCTAssertNil(snapshot.windows[1].resetsAt)
    }

    func testParserLabelsUsedThirdPartyBuckets() throws {
        let snapshot = try AntigravityUsageParser.parse(
            usageOutput(geminiFiveHour: 0, thirdPartyFiveHour: 0.45), now: capturedAt).get()

        XCTAssertEqual(snapshot.windows.map(\.label), ["5h", "7d", "3P 5h"])
        XCTAssertEqual(snapshot.windows[0].usedPercent, 100)
        XCTAssertEqual(snapshot.windows[2].usedPercent, 55, accuracy: 0.001)
        XCTAssertEqual(Set(snapshot.windows.map(\.id)).count, 3)
    }

    func testParserMapsSignedOutOutputToAuthenticationRequired() {
        guard case .failure(.authenticationRequired(let message)) =
            AntigravityUsageParser.parse(signedOutOutput, now: capturedAt)
        else { return XCTFail("Expected an authentication failure") }
        XCTAssertEqual(message, AntigravityUsageParser.signInMessage)
    }

    func testParserRejectsUnexpectedOutput() {
        let cases: [(String, String)] = [
            ("not json", "Antigravity /usage returned an unexpected format"),
            (#"{"status":"SUCCESS","command":{"data":{"groups":[]}}}"#,
             "Antigravity /usage returned no usage windows"),
            (#"{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[{"id":"x-1h","window":"1h","remaining_fraction":0.5}]}]}}}"#,
             "Antigravity /usage returned no usage windows"),
            (#"{"status":"ERROR","error":"model unavailable"}"#,
             "Antigravity /usage failed: model unavailable"),
        ]
        for (output, expected) in cases {
            switch AntigravityUsageParser.parse(Data(output.utf8), now: capturedAt) {
            case .success: XCTFail("Expected a failure for \(output)")
            case .failure(let error): XCTAssertEqual(error.localizedDescription, expected)
            }
        }
    }

    // MARK: - Command provider

    func testProviderUsesOnlyTheStandaloneUsageCommandInAPrivateDirectory() throws {
        let fixture = try FakeAntigravityCLI(output: usageOutput(), exitStatus: 0)
        defer { fixture.remove() }

        let snapshot = try fixture.provider.read(now: capturedAt).get()

        XCTAssertEqual(snapshot.windows.map(\.label), ["5h", "7d"])
        XCTAssertEqual(try fixture.recorded("args.txt"), "--version\nusage\n--json\n")
        XCTAssertEqual(try fixture.recorded("env.txt"), "true")
        XCTAssertEqual(
            URL(fileURLWithPath: try fixture.recorded("cwd.txt").trimmingCharacters(in: .newlines))
                .resolvingSymlinksInPath().path,
            fixture.probeDirectory.resolvingSymlinksInPath().path)
        let permissions = try FileManager.default.attributesOfItem(
            atPath: fixture.probeDirectory.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o700)
    }

    func testProviderNeverFallsBackToPrintModeOnOlderOrUnknownCLIs() throws {
        for version in ["1.5.17", "1.5.21", "unknown"] {
            let fixture = try FakeAntigravityCLI(output: usageOutput(), exitStatus: 0, version: version)
            defer { fixture.remove() }

            guard case .failure(let error) = fixture.provider.read(now: capturedAt)
            else { return XCTFail("Expected a setup error for \(version)") }
            XCTAssertTrue(error.localizedDescription.contains("1.5.22"))
            XCTAssertEqual(try fixture.recorded("args.txt"), "--version\n")
        }
    }

    func testStandaloneUsageReportsSignInOnStderrWithoutRetryingInPrintMode() throws {
        let fixture = try FakeAntigravityCLI(
            output: Data(), exitStatus: 1, version: "1.5.22",
            standardError: "Error: Please sign in to view account usage. Launch the CLI without arguments to sign in.")
        defer { fixture.remove() }

        guard case .failure(.authenticationRequired(let message)) = fixture.provider.read()
        else { return XCTFail("Expected a sign-in prompt in DockDeck") }
        XCTAssertEqual(message, AntigravityUsageParser.signInMessage)
        XCTAssertEqual(try fixture.recorded("args.txt"), "--version\nusage\n--json\n")
    }

    func testNetworkFailureDoesNotExposeStderrOrPauseForSignIn() throws {
        let fixture = try FakeAntigravityCLI(
            output: Data(), exitStatus: 1,
            standardError: "Error: retrieving quota summary: dial tcp: lookup private-host: no such host")
        defer { fixture.remove() }

        guard case .failure(.transport(let message)) = fixture.provider.read()
        else { return XCTFail("Expected a retryable error") }
        XCTAssertFalse(message.contains("private-host"))
        XCTAssertEqual(try fixture.recorded("args.txt"), "--version\nusage\n--json\n")
    }

    func testProviderReadsTheErrorJSONThatExitsWithStatusOne() throws {
        let fixture = try FakeAntigravityCLI(output: signedOutOutput, exitStatus: 1)
        defer { fixture.remove() }

        guard case .failure(.authenticationRequired) = fixture.provider.read(now: capturedAt)
        else { return XCTFail("Expected an authentication failure") }
    }

    func testProviderReportsOtherExitStatusesAndLocatesTheOverride() throws {
        let fixture = try FakeAntigravityCLI(output: Data(), exitStatus: 2)
        defer { fixture.remove() }

        switch fixture.provider.read(now: capturedAt) {
        case .success: XCTFail("Expected a failure")
        case .failure(let error):
            XCTAssertEqual(error.localizedDescription, "Antigravity /usage exited with status 2")
        }
        XCTAssertEqual(
            AntigravityUsageCommandProvider.locate(
                environment: ["DOCKDECK_ANTIGRAVITY_PATH": fixture.executable.path],
                homeDirectory: fixture.directory),
            fixture.executable)
    }

    func testLiveAntigravityUsageWhenRequested() throws {
        guard ProcessInfo.processInfo.environment["DOCKDECK_LIVE_ANTIGRAVITY_USAGE"] == "1" else {
            throw XCTSkip("Set DOCKDECK_LIVE_ANTIGRAVITY_USAGE=1 to check the installed agy CLI")
        }
        let snapshot = try AntigravityUsageCommandProvider().read().get()
        XCTAssertEqual(Array(snapshot.windows.map(\.label).prefix(2)), ["5h", "7d"])
        print("Antigravity usage windows: \(snapshot.windows.map(\.label).joined(separator: ", "))")
    }

    // MARK: - Store

    func testAntigravityStaysOffUntilEnabled() {
        let probe = AntigravityProbeRecorder(result: .failure(.transport("unused")))
        let store = UsageStore(antigravityUsage: probe.read)

        XCTAssertEqual(store.providers.map(\.id), [.codex, .claude])
        store.setEnabledProviders([])
        XCTAssertEqual(store.providers.map(\.id), [.codex, .claude])
        store.setEnabledProviders(UsageProviderID.allCases)
        XCTAssertEqual(store.providers.map(\.id), [.codex, .claude, .antigravity])
        XCTAssertEqual(probe.count, 0)
    }

    func testStoredProviderSelectionDefaultsToCodexAndClaude() {
        let key = "DockDeck.settings.enabledUsageProviders"
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }

        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(PanelSettings.enabledUsageProviders, [.codex, .claude])
        PanelSettings.enabledUsageProviders = [.antigravity, .codex]
        XCTAssertEqual(PanelSettings.enabledUsageProviders, [.codex, .antigravity])
    }

    func testWakeDefersDueProbeButAllowsManualRefresh() throws {
        let probe = AntigravityProbeRecorder(
            result: AntigravityUsageParser.parse(usageOutput(), now: capturedAt))
        let (store, queue, _) = try makeStore(probe)
        defer { store.stop() }

        // The runtime coordinator starts the store again after the display wakes.
        store.deferAntigravityProbeAfterWake()
        store.start()
        queue.sync {}
        XCTAssertEqual(probe.count, 0)
        XCTAssertTrue(store.refreshPlan(for: .antigravity).hasPrefix("Next check about"))

        waitForFreshness(.live, in: store) { store.refresh() }
        XCTAssertEqual(probe.count, 1)
    }

    func testProbeWaitsForItsScheduleAcrossSleepAndManualRefresh() throws {
        let probe = AntigravityProbeRecorder(
            result: AntigravityUsageParser.parse(usageOutput(), now: capturedAt))
        let (store, queue, _) = try makeStore(probe)
        defer { store.stop() }

        waitForFreshness(.live, in: store) { store.start() }
        XCTAssertEqual(store.providers.first?.windows.map(\.label), ["5h", "7d"])

        store.setSystemRefreshActive(false)
        store.setSystemRefreshActive(true)
        store.refresh()
        queue.sync {}
        RunLoop.main.run(until: Date() + 0.05)

        // Waking and a manual refresh inside the one-minute spacing must not relaunch agy.
        XCTAssertEqual(probe.count, 1)
        XCTAssertTrue(store.refreshPlan(for: .antigravity).hasPrefix("Next check about"))
    }

    func testSignInFailurePausesProbesAcrossLaunchesUntilAManualRefresh() throws {
        let probe = AntigravityProbeRecorder(result: .failure(.authenticationRequired("signed out")))
        let (first, queue, defaults) = try makeStore(probe)

        waitForFreshness(.signIn, in: first) { first.start() }
        XCTAssertEqual(first.refreshPlan(for: .antigravity), "Paused until you refresh")
        first.stop()

        // Relaunching the app must preserve the sign-in pause.
        let (second, _, _) = try makeStore(probe, queue: queue, defaults: defaults)
        defer { second.stop() }
        second.start()
        queue.sync {}
        RunLoop.main.run(until: Date() + 0.05)
        XCTAssertEqual(probe.count, 1)
        XCTAssertEqual(second.providers.first?.freshness, .signIn)
        XCTAssertEqual(second.providers.first?.detail, AntigravityUsageParser.signInMessage)

        probe.result = AntigravityUsageParser.parse(usageOutput(), now: capturedAt)
        waitForFreshness(.live, in: second) { second.refresh() }
        XCTAssertEqual(probe.count, 2)
        XCTAssertFalse(defaults.bool(forKey: "DockDeck.usage.antigravityProbePaused"))
    }

    func testStoppingCancelsARunningProbeAndIgnoresItsResult() throws {
        let started = expectation(description: "Antigravity probe started")
        let release = DispatchSemaphore(value: 0)
        let probe = AntigravityProbeRecorder(result: .failure(.authenticationRequired("late")))
        probe.onRead = {
            started.fulfill()
            _ = release.wait(timeout: .now() + 5)
        }
        let (store, queue, defaults) = try makeStore(probe)

        store.start()
        wait(for: [started], timeout: 2)
        store.stop()
        XCTAssertEqual(probe.lastCancellation?.isCancelled, true)

        release.signal()
        queue.sync {}
        RunLoop.main.run(until: Date() + 0.05)
        XCTAssertEqual(store.providers.first?.freshness, .loading)
        XCTAssertFalse(defaults.bool(forKey: "DockDeck.usage.antigravityProbePaused"))
    }

    // MARK: - Panel

    func testUsagePanelRendersThreeProvidersAtCompactSize() throws {
        let windows = [
            UsageWindow(durationMinutes: 300, usedPercent: 30, resetsAt: Date() + 7_200),
            UsageWindow(durationMinutes: 10_080, usedPercent: 8, resetsAt: Date() + 259_200),
        ]
        let store = UsageStore(initialProviders: UsageProviderID.allCases.map {
            ProviderUsage(
                id: $0, name: $0.title.uppercased(),
                windows: $0 == .claude
                    ? windows + [
                        UsageWindow(
                            durationMinutes: 0, usedPercent: 85, resetsAt: nil, customLabel: "FBL")
                    ] : windows,
                freshness: .live, detail: nil)
        })
        XCTAssertEqual(store.providers.map(\.id), [.codex, .claude, .antigravity])

        let size = NSSize(width: 214, height: 59)
        for layout in UsageLayout.allCases {
            var configuration = UsagePanelConfiguration(
                displayMode: .remaining, fontName: "Menlo", fontSize: 10,
                textColor: .theme, showsPace: true)
            configuration.layout = layout
            let view = NSHostingView(rootView:
                QuotaPanelView(
                    store: store, theme: Theme.theme(id: ""), configuration: configuration)
                    .frame(width: size.width, height: size.height))
            view.frame = NSRect(origin: .zero, size: size)
            view.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)

            XCTAssertEqual(view.frame.size, size)
            XCTAssertGreaterThan(bitmap.pixelsWide, 0)
            XCTAssertGreaterThan(bitmap.pixelsHigh, 0)
        }
    }

    func testUsageLayoutDefaultsToRowsAndPersists() {
        let key = "DockDeck.settings.usageLayout"
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }

        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(PanelSettings.usageLayout, .rows)
        XCTAssertEqual(UsagePanelConfiguration.current.layout, .rows)
        PanelSettings.usageLayout = .columns
        XCTAssertEqual(UserDefaults.standard.string(forKey: key), "columns")
        XCTAssertEqual(UsagePanelConfiguration.current.layout, .columns)
        UserDefaults.standard.set("grid", forKey: key)
        XCTAssertEqual(PanelSettings.usageLayout, .rows)
    }

    func testColumnMetricsFitTheTextToThePanelHeight() {
        func provider(_ id: UsageProviderID, _ labels: [String?]) -> ProviderUsage {
            ProviderUsage(
                id: id, name: id.title.uppercased(),
                windows: labels.enumerated().map { index, label in
                    UsageWindow(
                        durationMinutes: 300 * (index + 1), usedPercent: 10, resetsAt: nil,
                        customLabel: label)
                },
                freshness: .live, detail: nil)
        }
        let providers = [
            provider(.codex, [nil, nil]),
            provider(.claude, [nil, nil, "FBL"]),
            provider(.antigravity, [nil, nil, "3P 5h", "3P 7d"]),
        ]

        // Default Dock: a header and three lines leave room for 9 pt text.
        let compact = UsageColumnMetrics(panelHeight: 59, fontSize: 10, providers: providers)
        XCTAssertEqual(compact.fontSize, 9)
        XCTAssertEqual(compact.fontSizeLimit, 9)
        // Only the three visible windows count, and two-part labels close up.
        XCTAssertEqual(compact.labels, ["10h", "3P5h", "5h", "FBL"])
        XCTAssertEqual(compact.titles, ["Antigravity", "Claude", "Codex"])

        // A large font setting is capped by the height; a small Dock stops at 7 pt.
        XCTAssertEqual(
            UsageColumnMetrics(panelHeight: 59, fontSize: 14, providers: providers).fontSize, 9)
        XCTAssertEqual(
            UsageColumnMetrics(panelHeight: 44, fontSize: 10, providers: providers).fontSize, 7)
        // Two-line columns and a taller Dock keep the configured size minus one.
        XCTAssertEqual(
            UsageColumnMetrics(panelHeight: 59, fontSize: 12, providers: [providers[0]]).fontSize,
            11)
        XCTAssertEqual(
            UsageColumnMetrics(panelHeight: 88, fontSize: 10, providers: providers).fontSize, 9)
        XCTAssertEqual(UsageColumnMetrics(panelHeight: 59, fontSize: 10, providers: []).labels, [])

        // Beside a bar every value takes three characters.
        XCTAssertEqual(
            [0, 8, 99, 100].map(UsageColumnMetrics.compactPercent), ["0%", "8%", "99%", "100"])
    }

    // MARK: - Helpers

    private func makeStore(
        _ probe: AntigravityProbeRecorder,
        queue: DispatchQueue = DispatchQueue(label: "DockDeckTests.AntigravityProbe"),
        defaults: UserDefaults? = nil
    ) throws -> (UsageStore, DispatchQueue, UserDefaults) {
        let suite = "DockDeckTests.Antigravity.\(UUID().uuidString)"
        let defaults = try defaults ?? XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let store = UsageStore(
            antigravityUsage: probe.read,
            nextAntigravityProbeDelay: { 1_200 },
            antigravityProbeQueue: queue,
            defaults: defaults)
        store.setEnabledProviders([.antigravity])
        return (store, queue, defaults)
    }

    private func waitForFreshness(
        _ freshness: UsageFreshness, in store: UsageStore, after action: () -> Void
    ) {
        let reached = expectation(description: "Antigravity became \(freshness)")
        var fulfilled = false
        let cancellable = store.$providers.dropFirst().sink { providers in
            guard !fulfilled, providers.first?.freshness == freshness else { return }
            fulfilled = true
            reached.fulfill()
        }
        action()
        wait(for: [reached], timeout: 2)
        cancellable.cancel()
    }
}

private final class AntigravityProbeRecorder {
    private let lock = NSLock()
    private var storedResult: Result<UsageProviderSnapshot, UsageProviderError>
    private var storedCount = 0
    private var storedCancellation: Progress?
    var onRead: (() -> Void)?

    init(result: Result<UsageProviderSnapshot, UsageProviderError>) { storedResult = result }

    var result: Result<UsageProviderSnapshot, UsageProviderError> {
        get { lock.withLock { storedResult } }
        set { lock.withLock { storedResult = newValue } }
    }
    var count: Int { lock.withLock { storedCount } }
    var lastCancellation: Progress? { lock.withLock { storedCancellation } }

    func read(_ cancellation: Progress) -> Result<UsageProviderSnapshot, UsageProviderError> {
        lock.withLock {
            storedCount += 1
            storedCancellation = cancellation
        }
        onRead?()
        return result
    }
}

/// A shell script standing in for `agy`: it records how it was launched and prints a fixture.
private struct FakeAntigravityCLI {
    let directory: URL
    let executable: URL
    let probeDirectory: URL

    init(output: Data, exitStatus: Int32, version: String = "1.5.31", standardError: String = "") throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DockDeckTests-\(UUID().uuidString)", isDirectory: true)
        executable = directory.appendingPathComponent("agy")
        probeDirectory = directory.appendingPathComponent("probe", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try output.write(to: directory.appendingPathComponent("output.json"))
        try Data(standardError.utf8).write(to: directory.appendingPathComponent("stderr.txt"))
        let script = """
            #!/bin/sh
            printf '%s\\n' "$@" >> '\(directory.path)/args.txt'
            if [ "$1" = "--version" ]; then
                echo '\(version)'
                exit 0
            fi
            pwd -P > '\(directory.path)/cwd.txt'
            printf '%s' "$AGY_CLI_DISABLE_AUTO_UPDATE" > '\(directory.path)/env.txt'
            cat '\(directory.path)/output.json'
            cat '\(directory.path)/stderr.txt' >&2
            exit \(exitStatus)
            """
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: executable.path)
    }

    var provider: AntigravityUsageCommandProvider {
        AntigravityUsageCommandProvider(
            executableURL: executable, probeDirectory: probeDirectory, timeout: 10)
    }

    func recorded(_ name: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }
}
