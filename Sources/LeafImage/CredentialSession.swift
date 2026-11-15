import Foundation
import LeafImageCore

/// Keeps one authorized read in memory for this process. Nothing is cached on
/// disk; concurrent callers share the same read and denied reads do not loop.
@MainActor final class CredentialSession {
    private let reader: @Sendable () throws -> Credentials?
    private let writer: (Credentials) throws -> Void
    private var cached: Credentials?
    private var loaded = false
    private var failure: Error?
    private var inFlight: Task<Credentials?, Error>?

    init(reader: @escaping @Sendable () throws -> Credentials? = { try Keychain.load() },
         writer: @escaping (Credentials) throws -> Void = { try Keychain.save($0) }) {
        self.reader = reader
        self.writer = writer
    }

    func load(retryAfterFailure: Bool = false) async throws -> Credentials? {
        if loaded { return cached }
        if let inFlight { return try await inFlight.value }
        if retryAfterFailure { failure = nil }
        if let failure { throw failure }
        let read = reader
        let task = Task.detached(priority: .userInitiated) { try read() }
        inFlight = task
        defer { inFlight = nil }
        do {
            let credentials = try await task.value
            cached = credentials; loaded = true
            return credentials
        } catch {
            failure = error
            throw error
        }
    }

    func allowRetry() { failure = nil }

    func save(_ credentials: Credentials) throws {
        try writer(credentials)
        cached = credentials; loaded = true; failure = nil
    }
}
