import Foundation

public enum LeafError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let s) = self { return s }; return nil }
}

public enum Region: String, Codable, CaseIterable, Identifiable {
    case z0, cnEast2 = "cn-east-2", z1, z2, na0, as0, hanoi = "ap-southeast-2", hcm = "ap-southeast-3"
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .z0: return "华东 · 浙江"
        case .cnEast2: return "华东 · 浙江 2"
        case .z1: return "华北 · 河北"
        case .z2: return "华南 · 广东"
        case .na0: return "北美 · 洛杉矶"
        case .as0: return "亚太 · 新加坡"
        case .hanoi: return "亚太 · 河内"
        case .hcm: return "亚太 · 胡志明"
        }
    }
    public var endpoint: URL { URL(string: "https://up-\(rawValue).qiniup.com")! }
}

public enum LinkFormat: String, Codable, CaseIterable, Identifiable {
    case markdown = "Markdown", url = "URL", html = "HTML"
    public var id: String { rawValue }
}

public struct Configuration: Codable, Equatable {
    public var bucket = ""
    public var region: Region = .z0
    public var domain = ""
    public var prefix = "notes"
    public var format: LinkFormat = .markdown
    public var autoCopy = true
    public var resize = false
    public var maxDimension = 2560
    public var jpegCompression = false
    public var jpegQuality = 0.85
    public var hotkeyEnabled = true
    public var hotkeyCode: UInt32 = 35 // P
    public var hotkeyModifiers: UInt32 = 768 // Command + Shift
    public var hotkeyLabel = "⇧⌘P"
    public init() {}

    public func validated() throws -> Configuration {
        var c = self
        c.bucket = bucket.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !c.bucket.isEmpty, c.bucket.range(of: "^[A-Za-z0-9][A-Za-z0-9-]*$", options: .regularExpression) != nil else {
            throw LeafError.message("请输入正确的七牛空间名称（Bucket）。")
        }
        c.domain = try LinkBuilder.normalizedDomain(domain)
        c.prefix = prefix.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines))
        guard !c.prefix.contains("\\"), !c.prefix.components(separatedBy: "/").contains(where: { $0 == "." || $0 == ".." }), c.prefix.utf8.count < 400,
              c.prefix.rangeOfCharacter(from: .controlCharacters) == nil else { throw LeafError.message("路径前缀无效。请使用 notes 或 notes/images 这样的目录。") }
        guard (256...16384).contains(maxDimension), (0.1...1).contains(jpegQuality) else { throw LeafError.message("图片尺寸或压缩质量超出允许范围。") }
        return c
    }
}

public struct Credentials: Codable, Sendable {
    public var accessKey: String
    public var secretKey: String
    public init(accessKey: String, secretKey: String) { self.accessKey = accessKey; self.secretKey = secretKey }
    public var isValid: Bool { !accessKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !secretKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public enum UploadState: String, Codable {
    case waiting, uploading, succeeded, failed, cancelled
    public var label: String {
        switch self {
        case .waiting: return "等待上传"
        case .uploading: return "上传中"
        case .succeeded: return "已上传"
        case .failed: return "上传失败"
        case .cancelled: return "已取消"
        }
    }
}

public struct UploadRecord: Codable, Identifiable {
    public let id: UUID
    public let batchID: UUID
    public let order: Int
    public let createdAt: Date
    public var name: String
    public var key: String
    public var bucket: String
    public var domain: String
    public var region: Region
    public var mime: String
    public var bytes: Int
    public var state: UploadState = .waiting
    public var message: String?
    public var hash: String?
    public var isTest: Bool
    public var url: String { (try? LinkBuilder.url(domain: domain, key: key)) ?? "" }

    public init(id: UUID = UUID(), batchID: UUID, order: Int, name: String, key: String, config: Configuration, mime: String, bytes: Int, isTest: Bool = false) {
        self.id = id; self.batchID = batchID; self.order = order; self.createdAt = Date()
        self.name = name; self.key = key; self.bucket = config.bucket; self.domain = config.domain
        self.region = config.region; self.mime = mime; self.bytes = bytes; self.isTest = isTest
    }
}

public enum LinkBuilder {
    public static func normalizedDomain(_ value: String) throws -> String {
        var s = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let c = URLComponents(string: s), ["https", "http"].contains(c.scheme ?? ""), let host = c.host, !host.isEmpty,
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              c.path.isEmpty || c.path == "/", c.port == nil || c.port == (c.scheme == "https" ? 443 : 80) else {
            throw LeafError.message("访问域名应为 HTTP 或 HTTPS 地址，例如 http://images.example.com，不包含路径或查询参数。")
        }
        return (c.scheme ?? "https") + "://" + host.lowercased()
    }

    public static func url(domain: String, key: String) throws -> String {
        let base = try normalizedDomain(domain)
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")
        guard let encoded = key.addingPercentEncoding(withAllowedCharacters: safe) else { throw LeafError.message("无法编码图片路径。") }
        return base + "/" + encoded
    }

    public static func make(url: String, name: String, format: LinkFormat) -> String {
        let title = (name as NSString).deletingPathExtension.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        switch format {
        case .url: return url
        case .markdown:
            let escaped = title.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
            return "![\(escaped)](\(url))"
        case .html: return "<img src=\"\(html(url))\" alt=\"\(html(title))\" />"
        }
    }

    private static func html(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    public static func objectKey(prefix: String, extension ext: String, date: Date = Date(), id: UUID = UUID()) -> String {
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy/MM"
        return [prefix, df.string(from: date), id.uuidString.lowercased() + "." + ext.lowercased()].filter { !$0.isEmpty }.joined(separator: "/")
    }
}
