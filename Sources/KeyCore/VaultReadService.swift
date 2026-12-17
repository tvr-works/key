import Foundation

struct VaultReadValue: Equatable, Sendable {
    let type: SecretEntryType
    let plaintext: String
}

/// Supplies logical values from the storage format selected by the helper.
///
/// Implementations own the complete trust-to-read operation. Callers must not
/// authorize through this seam and then reopen storage independently.
protocol VaultReadServicing: Sendable {
    /// Opens and authenticates the selected vault without creating or
    /// repairing key material.
    func unlock() throws
    func read(name: String, allowStale: Bool) throws -> VaultReadValue
    /// Resolve the entire set under one current authority, without stale fallback.
    func readForRun(_ entries: RunEntries) throws -> [String]
    func list(allowStale: Bool) throws -> [String]
}

extension VaultReadServicing {
    // Readers without current-state batch support must never emulate it with
    // independent reads, which could span vault revisions.
    func readForRun(_: RunEntries) throws -> [String] {
        throw AppError.operationRefused("This vault reader cannot supply secrets to a command.")
    }
}

/// The helper receives entry names in mapping order, never a program or its arguments.
struct RunEntries: Sendable {
    let names: [String]

    init(_ names: [String]) throws {
        guard !names.isEmpty else { throw AppError.usage("Choose at least one entry with --env NAME=entry.") }
        self.names = try names.map(normalizedV3EntryName)
    }

    func resolve(_ read: (String) throws -> VaultReadValue) throws -> [String] {
        var cache: [String: String] = [:]
        var remaining = sysconf(_SC_ARG_MAX)
        return try names.map { name in
            let secret: String
            if let cached = cache[name] {
                secret = cached
            } else {
                let value = try read(name)
                guard value.type == .secret else {
                    throw AppError.invalidSecret("'\(name)' is an authenticator. Choose a regular secret for --env.")
                }
                guard !value.plaintext.utf8.contains(0) else {
                    throw AppError.invalidSecret("'\(name)' contains a null byte and cannot be an environment variable.")
                }
                secret = value.plaintext
                cache[name] = secret
            }
            remaining -= secret.utf8.count + 1
            guard remaining >= 0 else {
                throw AppError.operationRefused("The selected secrets exceed the macOS command size limit.")
            }
            return secret
        }
    }
}

/// Owns the lifecycle of the vault-key session selected by the helper.
///
/// Version 2 currently delegates this responsibility to `VaultKeyStoring`.
/// Permanent version 3 keeps its key only in a separate wrapper-backed memory
/// session, so the request handler needs this narrow format-neutral seam for
/// `key lock` and `key status`.
protocol VaultSessionServicing: KeySessionStatusReporting, Sendable {
    func lock()
}
