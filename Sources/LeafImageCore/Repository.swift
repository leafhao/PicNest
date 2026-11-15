import Foundation

public final class Repository {
    public let root: URL
    public let encoder: JSONEncoder
    public init(root: URL) throws {
        self.root = root
        encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        for dir in [root, root.appendingPathComponent("Staging"), root.appendingPathComponent("Thumbnails")] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
    }
    public func read<T: Decodable>(_ type: T.Type, name: String, default fallback: T) throws -> T {
        let url = root.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return fallback }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
    public func write<T: Encodable>(_ value: T, name: String) throws {
        let url = root.appendingPathComponent(name)
        try encoder.encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    public func staged(_ id: UUID) -> URL { root.appendingPathComponent("Staging/\(id.uuidString)") }
    public func thumbnail(_ id: UUID) -> URL { root.appendingPathComponent("Thumbnails/\(id.uuidString).png") }
    public func removeStaged(_ id: UUID) { try? FileManager.default.removeItem(at: staged(id)) }
    public func removeFiles(_ id: UUID) { removeStaged(id); try? FileManager.default.removeItem(at: thumbnail(id)) }
    public static func recover(_ records: [UploadRecord]) -> [UploadRecord] {
        records.map { original in
            var r = original
            if r.state == .waiting || r.state == .uploading {
                r.state = .failed; r.message = "上次退出时上传尚未完成。可手动重试；同名文件不会被覆盖。"
            }
            return r
        }
    }
}
