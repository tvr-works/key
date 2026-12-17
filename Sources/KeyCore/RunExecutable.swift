import Darwin
import Foundation

struct CommandLaunchError: Error {
    let message: String
    let exitCode: Int32
}

/// Resolve against the caller's PATH before authentication. Keep the file open
/// across the vault read so a replacement cannot reuse its file identifier.
final class RunExecutable {
    private let path: String
    private let arguments: [String]
    private let descriptor: Int32
    private let original: stat

    private static let changed = CommandLaunchError(
        message: "The command changed or became unavailable. Check it before trying again.", exitCode: 126
    )

    init(arguments: [String]) throws {
        guard let program = arguments.first, !program.isEmpty,
              !arguments.contains(where: { $0.utf8.contains(0) }) else {
            throw AppError.usage("Specify a command after --.")
        }
        self.arguments = arguments
        let searchPath = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let directories = program.utf8.contains(0x2F) ? [""] : searchPath.components(separatedBy: ":")
        var inaccessible = false
        for directory in directories {
            let candidate = directory.isEmpty ? program : "\(directory)/\(program)"
            var info = stat()
            guard stat(candidate, &info) == 0 else {
                if errno != ENOENT && errno != ENOTDIR { inaccessible = true }
                continue
            }
            guard (info.st_mode & S_IFMT) == S_IFREG, access(candidate, X_OK) == 0 else {
                inaccessible = true
                continue
            }
            let fd = open(candidate, O_EXEC | O_CLOEXEC | O_NONBLOCK | O_NOCTTY)
            guard fd >= 0 else {
                throw CommandLaunchError(message: "Cannot open '\(program)' for execution.", exitCode: 126)
            }
            var opened = stat()
            guard fstat(fd, &opened) == 0, Self.matches(info, opened) else {
                close(fd)
                throw Self.changed
            }
            descriptor = fd
            original = opened
            path = candidate
            return
        }
        if inaccessible {
            throw CommandLaunchError(message: "Cannot execute '\(program)'. Check its permissions.", exitCode: 126)
        }
        throw CommandLaunchError(message: "Command not found: \(program)", exitCode: 127)
    }

    deinit { close(descriptor) }

    private static func matches(_ lhs: stat, _ rhs: stat) -> Bool {
        lhs.st_dev == rhs.st_dev && lhs.st_ino == rhs.st_ino && lhs.st_size == rhs.st_size
            && lhs.st_mtimespec.tv_sec == rhs.st_mtimespec.tv_sec && lhs.st_mtimespec.tv_nsec == rhs.st_mtimespec.tv_nsec
            && lhs.st_ctimespec.tv_sec == rhs.st_ctimespec.tv_sec && lhs.st_ctimespec.tv_nsec == rhs.st_ctimespec.tv_nsec
    }

    /// Replace the CLI, keeping the terminal, process group, working directory
    /// and exit semantics. Never expand a shell string or mutate the parent environment.
    func launch(mappings: [RunMapping], values: [String]) throws -> Never {
        var environment = ProcessInfo.processInfo.environment
        for (mapping, value) in zip(mappings, values) {
            environment[mapping.variable] = value
        }
        let assignments = environment.map { "\($0.key)=\($0.value)" }
        try withCStringArray(arguments) { argv in
            try withCStringArray(assignments) { envp in
                // Detect changes during approval. macOS execve still looks up the
                // path, so the command and its enclosing directories must be trusted.
                var current = stat()
                guard stat(path, &current) == 0, Self.matches(original, current) else { throw Self.changed }
                execve(path, argv, envp)
                let code = errno
                if code == E2BIG {
                    throw CommandLaunchError(message: "The arguments and environment exceed the macOS command size limit.", exitCode: 126)
                }
                throw CommandLaunchError(message: "Cannot start '\(arguments[0])': \(String(cString: strerror(code)))", exitCode: 126)
            }
        }
    }

    private func withCStringArray(
        _ strings: [String],
        _ body: ([UnsafeMutablePointer<CChar>?]) throws -> Never
    ) throws -> Never {
        var pointers = strings.map { strdup($0) }
        defer { pointers.forEach { free($0) } }
        guard !pointers.contains(nil) else {
            throw CommandLaunchError(message: "Not enough memory to start the command.", exitCode: 126)
        }
        pointers.append(nil)
        try body(pointers)
    }
}
