import XCTest
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import LeafImageCore

final class CoreTests: XCTestCase {
    func testUploadTokenMatchesIndependentHMACFixture() throws {
        let token = try QiniuToken.make(credentials: Credentials(accessKey: "dummy-access", secretKey: "dummy-secret"), bucket: "test-bucket", key: "notes/a.png", now: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(token, "dummy-access:i6vU5v-Yh3nP55TgU3CT6CNmNEY=:eyJkZWFkbGluZSI6MTcwMDAwMzYwMCwiaW5zZXJ0T25seSI6MSwic2NvcGUiOiJ0ZXN0LWJ1Y2tldDpub3Rlcy9hLnBuZyJ9")
    }

    func testDomainAndImagePathEncoding() throws {
        XCTAssertEqual(try LinkBuilder.normalizedDomain(" images.example.com/ "), "https://images.example.com")
        XCTAssertEqual(try LinkBuilder.normalizedDomain("http://images.example.com/"), "http://images.example.com")
        XCTAssertEqual(try LinkBuilder.url(domain: "http://images.example.com", key: "a b.png"), "http://images.example.com/a%20b.png")
        XCTAssertTrue(Region.allCases.allSatisfy { $0.endpoint.scheme == "https" })
        XCTAssertEqual(try LinkBuilder.url(domain: "https://images.example.com", key: "笔记/a b(1)#%.png"), "https://images.example.com/%E7%AC%94%E8%AE%B0/a%20b%281%29%23%25.png")
        for invalid in ["ftp://example.com", "https://example.com/path", "https://user:pass@example.com", "https://example.com?x=1", "https://example.com#x", ""] {
            XCTAssertThrowsError(try LinkBuilder.normalizedDomain(invalid), invalid)
        }
    }

    func testMarkdownAndHTMLEscapeUntrustedNames() {
        XCTAssertEqual(LinkBuilder.make(url: "https://example.com/a.png", name: "a[b]\\c\n.png", format: .markdown), "![a\\[b\\]\\\\c ](https://example.com/a.png)")
        XCTAssertEqual(LinkBuilder.make(url: "https://example.com/a.png", name: "\"<a>&.png", format: .html), "<img src=\"https://example.com/a.png\" alt=\"&quot;&lt;a&gt;&amp;\" />")
    }

    func testFreshInstallRequiresDomainAndSavedDomainIsPreserved() throws {
        var config = Configuration()
        XCTAssertTrue(config.domain.isEmpty)
        config.bucket = "test-bucket"
        XCTAssertThrowsError(try config.validated())
        config.domain = "http://custom.example.com"
        let saved = try JSONEncoder().encode(config)
        let restored = try JSONDecoder().decode(Configuration.self, from: saved)
        XCTAssertEqual(try restored.validated().domain, "http://custom.example.com")
    }

    func testValidationAndUniqueKeys() throws {
        var c = Configuration(); c.domain = "https://images.example.com"; c.bucket = "test-bucket"; c.prefix = "/notes/"
        XCTAssertEqual(try c.validated().prefix, "notes")
        c.prefix = "notes/../outside"; XCTAssertThrowsError(try c.validated())
        c.prefix = "notes"; c.bucket = "bad:scope"; XCTAssertThrowsError(try c.validated())
        let keys = (0..<100).map { _ in LinkBuilder.objectKey(prefix: "notes", extension: "PNG") }
        XCTAssertEqual(Set(keys).count, 100)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("notes/") && $0.hasSuffix(".png") })
    }

    func testMultipartBinaryDataAndFields() {
        let payload = Data([0, 255, 13, 10, 7])
        let body = QiniuService.multipart(token: "test-token", key: "notes/图片.png", mime: "image/png", file: payload, boundary: "test-boundary")
        XCTAssertNotNil(body.range(of: payload))
        XCTAssertTrue(body.starts(with: Data("--test-boundary\r\n".utf8)))
        XCTAssertTrue(body.suffix(19) == Data("--test-boundary--\r\n".utf8).suffix(19))
        XCTAssertNotNil(body.range(of: Data("name=\"key\"\r\n\r\nnotes/图片.png\r\n".utf8)))
    }

    func testPersistenceRecoveryDoesNotLoseSuccessOrRetryPayload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try Repository(root: root)
        var c = Configuration(); c.domain = "http://images.example.com"; c.bucket = "bucket"
        var active = UploadRecord(batchID: UUID(), order: 0, name: "a.png", key: "a.png", config: c, mime: "image/png", bytes: 3)
        active.state = .uploading
        var success = UploadRecord(batchID: UUID(), order: 1, name: "b.png", key: "b.png", config: c, mime: "image/png", bytes: 3)
        success.state = .succeeded
        try Data([1, 2, 3]).write(to: repo.staged(active.id))
        try repo.write([active, success], name: "history.json")
        let recovered = Repository.recover(try repo.read([UploadRecord].self, name: "history.json", default: []))
        XCTAssertEqual(recovered.map(\.state), [.failed, .succeeded])
        XCTAssertEqual(try Data(contentsOf: repo.staged(active.id)), Data([1, 2, 3]))
        XCTAssertEqual(recovered[1].url, "http://images.example.com/b.png")
        try Data("corrupt".utf8).write(to: root.appendingPathComponent("history.json"))
        XCTAssertThrowsError(try repo.read([UploadRecord].self, name: "history.json", default: []))
    }

    func testOriginalBytesAndTransparentResize() throws {
        let original = try makePNG(width: 800, height: 400)
        let untouched = try ImageProcessor.prepare(data: original, config: Configuration())
        XCTAssertEqual(untouched.data, original)
        var c = Configuration(); c.resize = true; c.maxDimension = 256
        let resized = try ImageProcessor.prepare(data: original, config: c)
        let source = CGImageSourceCreateWithData(resized.data as CFData, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)! as NSDictionary
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 256)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 128)
        XCTAssertEqual(properties[kCGImagePropertyHasAlpha] as? Bool, true)
        XCTAssertThrowsError(try ImageProcessor.prepare(data: Data("not an image".utf8), config: c))
    }

    func testAnimatedGIFIsPreserved() throws {
        let raw = try makePNG(width: 32, height: 32)
        let source = CGImageSourceCreateWithData(raw as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, 2, nil)!
        CGImageDestinationAddImage(dest, image, nil); CGImageDestinationAddImage(dest, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        var c = Configuration(); c.resize = true; c.jpegCompression = true
        let result = try ImageProcessor.prepare(data: data as Data, config: c)
        XCTAssertEqual(result.data, data as Data)
        XCTAssertEqual(result.mime, "image/gif")
    }

    private func makePNG(width: Int, height: Int) throws -> Data {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.3, alpha: 0.5)); context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try ImageProcessor.encode(context.makeImage()!, type: .png, quality: 1)
    }
}

final class UploadTests: XCTestCase {
    var session: URLSession!
    override func setUp() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockProtocol.self]
        session = URLSession(configuration: config)
    }
    override func tearDown() { session.invalidateAndCancel(); MockProtocol.handler = nil }

    func testSuccessfulUploadAndPublicURLCheck() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([1, 2, 3]).write(to: file); defer { try? FileManager.default.removeItem(at: file) }
        var config = Configuration(); config.domain = "https://images.example.com"; config.bucket = "bucket"; config.region = .z2
        let record = UploadRecord(batchID: UUID(), order: 0, name: "a.png", key: "notes/a.png", config: config, mime: "image/png", bytes: 3)
        MockProtocol.handler = { request in
            XCTAssertEqual(request.url?.host, "up-z2.qiniup.com")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertTrue(request.value(forHTTPHeaderField: "Content-Type")!.contains("multipart/form-data"))
            return (200, Data("{\"key\":\"notes/a.png\",\"hash\":\"etag\"}".utf8))
        }
        let result = try await QiniuService().upload(file: file, record: record, credentials: Credentials(accessKey: "dummy", secretKey: "dummy"), session: session) { _ in }
        XCTAssertEqual(result.key, record.key)
        MockProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "HEAD")
            XCTAssertEqual(request.url?.host, "images.example.com")
            return (200, Data())
        }
        try await QiniuService().checkPublicURL(URL(string: record.url)!, session: session)
    }

    func testUploadFailuresAndMalformedSuccess() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([1]).write(to: file); defer { try? FileManager.default.removeItem(at: file) }
        var config = Configuration(); config.domain = "https://images.example.com"; config.bucket = "bucket"
        let record = UploadRecord(batchID: UUID(), order: 0, name: "a.png", key: "a.png", config: config, mime: "image/png", bytes: 1)
        for (status, body) in [(403, "{}"), (614, "{}"), (200, "{\"key\":\"wrong.png\",\"hash\":\"x\"}"), (200, "garbage")] {
            MockProtocol.handler = { _ in (status, Data(body.utf8)) }
            do {
                _ = try await QiniuService().upload(file: file, record: record, credentials: Credentials(accessKey: "dummy", secretKey: "dummy"), session: session) { _ in }
                XCTFail("Expected failure for \(status)")
            } catch { XCTAssertFalse(error.localizedDescription.isEmpty) }
        }
    }

    func testDomainFailureIsSeparateFromUpload() async throws {
        MockProtocol.handler = { _ in (404, Data()) }
        do { try await QiniuService().checkPublicURL(URL(string: "https://images.example.com/test.png")!, session: session); XCTFail() }
        catch { XCTAssertTrue(error.localizedDescription.contains("上传已成功")) }
    }
}

final class MockProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (status, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}
