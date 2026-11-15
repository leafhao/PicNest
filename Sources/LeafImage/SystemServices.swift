import AppKit
import Security
import Carbon
import LeafImageCore

enum Keychain {
    static let service = Bundle.main.object(forInfoDictionaryKey: "PicNestKeychainService") as? String
        ?? "\(Bundle.main.bundleIdentifier ?? "app.picnest.PicNest").qiniu"
    static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "credentials"]
    }
    static func containsCredentials() throws -> Bool {
        // Startup only needs item metadata. Never ask SecurityAgent for secret
        // data before the app has a window in which to explain the operation.
        var q = query()
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        q[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        let status = SecItemCopyMatching(q as CFDictionary, nil)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else { throw failure(status) }
        return true
    }
    static func load() throws -> Credentials? {
        var q = query(); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw failure(status) }
        return try JSONDecoder().decode(Credentials.self, from: data)
    }
    static func save(_ credentials: Credentials) throws {
        let data = try JSONEncoder().encode(credentials)
        let status = SecItemUpdate(query() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query(); q[kSecValueData as String] = data; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let result = SecItemAdd(q as CFDictionary, nil)
            guard result == errSecSuccess else { throw failure(result) }
        } else if status != errSecSuccess { throw failure(status) }
    }
    static func failure(_ status: OSStatus) -> Error {
        if status == errSecUserCanceled || status == errSecAuthFailed || status == errSecInteractionNotAllowed {
            return LeafError.message("未获得钥匙串授权，已停止读取密钥。你可以稍后重试；密码只需在 macOS 系统授权窗口中输入，不要填写到 PicNest 或聊天里。")
        }
        return LeafError.message("钥匙串访问失败（\(status)）。请检查系统钥匙串是否已解锁。")
    }
}

final class HotkeyManager {
    private var hotkey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var action: (() -> Void)?
    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, data in
            guard let data else { return noErr }
            let instance = Unmanaged<HotkeyManager>.fromOpaque(data).takeUnretainedValue()
            DispatchQueue.main.async { instance.action?() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func register(_ config: Configuration) throws {
        if let hotkey { UnregisterEventHotKey(hotkey); self.hotkey = nil }
        guard config.hotkeyEnabled else { return }
        let status = RegisterEventHotKey(config.hotkeyCode, config.hotkeyModifiers, EventHotKeyID(signature: 0x4C454146, id: 1), GetApplicationEventTarget(), 0, &hotkey)
        guard status == noErr else { throw LeafError.message("快捷键已被占用或无法注册，请换一组组合键。") }
    }
    deinit { if let hotkey { UnregisterEventHotKey(hotkey) }; if let handler { RemoveEventHandler(handler) } }
}

struct SourceImage {
    let name: String
    let url: URL?
    let data: Data?
    static func file(_ url: URL) -> SourceImage { SourceImage(name: url.lastPathComponent, url: url, data: nil) }
    func read() throws -> Data {
        if let data { return data }
        guard let url, url.isFileURL else { throw LeafError.message("仅支持本地图片文件。") }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize, size <= ImageProcessor.maxBytes else { throw LeafError.message("\(name)：不是普通文件或超过 50 MB。") }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }
}

enum Clipboard {
    static func images(from pasteboard: NSPasteboard = .general) throws -> [SourceImage] {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return urls.map(SourceImage.file)
        }
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = "截图 \(df.string(from: Date()))"
        if let data = pasteboard.data(forType: .png) { return [SourceImage(name: name + ".png", url: nil, data: data)] }
        if let data = pasteboard.data(forType: .tiff) { return [SourceImage(name: name + ".tiff", url: nil, data: data)] }
        throw LeafError.message("剪贴板中没有图片。按 ⌃⇧⌘4 截图到剪贴板，或在 Finder 中复制图片后再上传。")
    }
    static func write(_ string: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(string, forType: .string) }
}
