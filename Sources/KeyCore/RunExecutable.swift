import Darwin
import Foundation

struct CommandLaunchError: Error {
    let message: String
    let exitCode: Int32
}

/// Resolve against the caller's PATH before authentication. Supplying PATH to
/// the command cannot change which initial executable receives the secrets.
struct RunExecutable {
    private let path: String
    private let arguments: [String]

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
            path = candidate
            return
        }
        if inaccessible {
            throw CommandLaunchError(message: "Cannot execute '\(program)'. Check its permissions.", exitCode: 126)
        }
        throw CommandLaunchError(message: "Command not found: \(program)", exitCode: 127)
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
