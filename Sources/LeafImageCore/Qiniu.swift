import Foundation
import CryptoKit

public enum QiniuToken {
    public static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    }
    public static func make(credentials: Credentials, bucket: String, key: String, now: Date = Date()) throws -> String {
        let policy: [String: Any] = ["scope": "\(bucket):\(key)", "deadline": Int(now.timeIntervalSince1970) + 3600, "insertOnly": 1]
        let encoded = base64URL(try JSONSerialization.data(withJSONObject: policy, options: [.sortedKeys, .withoutEscapingSlashes]))
        let signature = HMAC<Insecure.SHA1>.authenticationCode(for: Data(encoded.utf8), using: SymmetricKey(data: Data(credentials.secretKey.utf8)))
        return "\(credentials.accessKey):\(base64URL(Data(signature))):\(encoded)"
    }
}

public struct QiniuResponse: Decodable {
    public let key: String
    public let hash: String
}

public struct QiniuService {
    public init() {}

    public static func multipart(token: String, key: String, mime: String, file: Data, boundary: String) -> Data {
        var body = Data()
        func append(_ s: String) { body.append(Data(s.utf8)) }
        for (name, value) in [("token", token), ("key", key)] {
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"image\"\r\nContent-Type: \(mime)\r\n\r\n")
        body.append(file); append("\r\n--\(boundary)--\r\n")
        return body
    }

    public func upload(file: URL, record: UploadRecord, credentials: Credentials, session: URLSession = .shared, progress: @escaping (Double) -> Void) async throws -> QiniuResponse {
        try Task.checkCancellation()
        let data = try Data(contentsOf: file)
        let token = try QiniuToken.make(credentials: credentials, bucket: record.bucket, key: record.key)
        let boundary = "LeafImage-" + UUID().uuidString
        let body = Self.multipart(token: token, key: record.key, mime: record.mime, file: data, boundary: boundary)
        var request = URLRequest(url: record.region.endpoint)
        request.httpMethod = "POST"; request.timeoutInterval = 90
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let delegate = UploadProgress(progress)
        let (responseData, response) = try await session.upload(for: request, from: body, delegate: delegate)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw LeafError.message("上传服务未返回有效响应。") }
        guard http.statusCode == 200 else { throw LeafError.message(Self.failureMessage(status: http.statusCode, data: responseData)) }
        guard let result = try? JSONDecoder().decode(QiniuResponse.self, from: responseData), result.key == record.key, !result.hash.isEmpty else {
            throw LeafError.message("七牛返回的数据与上传文件不匹配，请检查空间设置。")
        }
        return result
    }

    public static func failureMessage(status: Int, data: Data) -> String {
        let raw = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String ?? ""
        if raw.lowercased().contains("region") { return "存储区域不匹配，请在设置中选择 Bucket 所在区域。" }
        switch status {
        case 401, 403: return "七牛拒绝上传（\(status)）：请检查密钥、空间权限和系统时间。"
        case 614: return "目标文件已存在。为避免覆盖，请使用“新建副本重试”。"
        case 631: return "空间不存在，请检查 Bucket 名称和所属账号。"
        case 413: return "图片超出服务端允许的大小。"
        case 429: return "上传请求过于频繁，请稍后重试。"
        case 500...599: return "七牛服务暂时不可用（\(status)），请稍后重试。"
        default: return "上传失败（HTTP \(status)）。请检查空间配置和网络。"
        }
    }

    public func checkPublicURL(_ url: URL, session: URLSession = .shared) async throws {
        var request = URLRequest(url: url); request.httpMethod = "HEAD"; request.timeoutInterval = 20
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw LeafError.message("上传已成功，但图片域名访问失败（HTTP \(status)）。请检查域名绑定、HTTPS 和空间的公开访问设置。")
        }
    }
}

private final class UploadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let callback: (Double) -> Void
    init(_ callback: @escaping (Double) -> Void) { self.callback = callback }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        if totalBytesExpectedToSend > 0 { callback(Double(totalBytesSent) / Double(totalBytesExpectedToSend)) }
    }
    // Never forward a signed upload body to a redirect destination.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
