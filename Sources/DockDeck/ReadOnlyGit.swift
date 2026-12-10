import Foundation

/// Git status can invoke programs selected by repository configuration. Run the
/// real toolchain binary without child processes, filesystem writes or networking.
enum ReadOnlyGit {
    private static let environment = [
        "PATH": "/usr/bin:/bin", "HOME": "/var/empty", "LC_ALL": "C",
        "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0",
    ]
    private static let gitPath: String? = {
        // /usr/bin/git is a launcher. Resolve it outside the selected repository.
        guard let output = try? BoundedProcessRunner.run(
            executableURL: URL(fileURLWithPath: "/usr/bin/xcrun"), arguments: ["--find", "git"],
            currentDirectoryURL: URL(fileURLWithPath: "/"), environment: environment,
            maximumOutputBytes: 4096),
            let path = String(data: output, encoding: .utf8)?.trimmingCharacters(in: .newlines),
            path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path) else { return nil }
        return URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }()
    private static let profile = """
        (version 1)
        (allow default)
        (deny network*)
        (deny file-write*)
        (allow file-write-data (literal "/dev/null"))
        (deny process-fork)
        (deny process-exec)
        (allow process-exec (literal (param "GIT")))
        """

    static func run(_ arguments: [String], in directory: URL, cancellation: Progress?) throws -> Data {
        guard let gitPath else { throw ProjectPulseError.gitUnavailable }
        return try BoundedProcessRunner.run(
            executableURL: URL(fileURLWithPath: "/usr/bin/sandbox-exec"),
            arguments: ["-D", "GIT=" + gitPath, "-p", profile, gitPath,
                        "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"] + arguments,
            currentDirectoryURL: directory, environment: environment, cancellation: cancellation)
    }

    static func githubOrigin(_ data: Data) -> String? {
        guard let remote = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .newlines),
            let prefix = ["https://github.com/", "git@github.com:", "ssh://git@github.com/"]
                .first(where: { remote.hasPrefix($0) }) else { return nil }
        var path = String(remote.dropFirst(prefix.count))
        if path.hasSuffix(".git") { path.removeLast(4) }
        guard let name = ProjectPulseConfiguration.normalizedGitHubRepository(path), name == path else { return nil }
        return "github.com/" + name
    }
}
