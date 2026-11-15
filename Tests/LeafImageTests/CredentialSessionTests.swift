import XCTest
import Foundation
import LeafImageCore
@testable import LeafImage

final class CredentialSessionTests: XCTestCase {
    @MainActor func testConcurrentAndRepeatedReadsAuthorizeOnce() async throws {
        let fixture = CredentialFixture()
        let session = CredentialSession(reader: { try fixture.read() }, writer: { _ in })
        let results = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<25 { group.addTask { try await session.load()?.accessKey ?? "" } }
            var values: [String] = []
            for try await value in group { values.append(value) }
            return values
        }
        XCTAssertEqual(results, Array(repeating: "dummy-access", count: 25))
        _ = try await session.load()
        XCTAssertEqual(fixture.readCount, 1)
    }

    @MainActor func testDeniedReadDoesNotPromptAgainUntilExplicitRetry() async throws {
        let fixture = CredentialFixture(denyFirstRead: true)
        let session = CredentialSession(reader: { try fixture.read() }, writer: { _ in })
        for _ in 0..<5 {
            do { _ = try await session.load(); XCTFail("Authorization should fail") }
            catch { XCTAssertEqual(error.localizedDescription, "denied") }
        }
        XCTAssertEqual(fixture.readCount, 1)
        let value = try await session.load(retryAfterFailure: true)
        XCTAssertEqual(value?.accessKey, "dummy-access")
        XCTAssertEqual(fixture.readCount, 2)
        _ = try await session.load()
        XCTAssertEqual(fixture.readCount, 2)
    }

    @MainActor func testSavedCredentialsReplaceCacheWithoutReadingKeychain() async throws {
        let fixture = CredentialFixture()
        var saved: Credentials?
        let session = CredentialSession(reader: { try fixture.read() }, writer: { saved = $0 })
        try session.save(Credentials(accessKey: "new-access", secretKey: "new-secret"))
        let value = try await session.load()
        XCTAssertEqual(saved?.accessKey, "new-access")
        XCTAssertEqual(value?.accessKey, "new-access")
        XCTAssertEqual(fixture.readCount, 0)
    }

    @MainActor func testFailedSaveRetainsPreviousAuthorizedCredentials() async throws {
        let fixture = CredentialFixture()
        let session = CredentialSession(reader: { try fixture.read() }, writer: { _ in throw LeafError.message("write denied") })
        _ = try await session.load()
        XCTAssertThrowsError(try session.save(Credentials(accessKey: "unsaved", secretKey: "unsaved")))
        let value = try await session.load()
        XCTAssertEqual(value?.accessKey, "dummy-access")
        XCTAssertEqual(fixture.readCount, 1)
    }
}

private final class CredentialFixture: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private let denyFirstRead: Bool
    init(denyFirstRead: Bool = false) { self.denyFirstRead = denyFirstRead }
    var readCount: Int { lock.lock(); defer { lock.unlock() }; return count }
    func read() throws -> Credentials? {
        lock.lock(); count += 1; let current = count; lock.unlock()
        Thread.sleep(forTimeInterval: 0.02)
        if denyFirstRead && current == 1 { throw LeafError.message("denied") }
        return Credentials(accessKey: "dummy-access", secretKey: "dummy-secret")
    }
}
