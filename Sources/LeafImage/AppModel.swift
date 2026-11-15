import SwiftUI
import AppKit
import LeafImageCore
import UniformTypeIdentifiers
@preconcurrency import UserNotifications

@MainActor final class AppModel: ObservableObject {
    @Published var config = Configuration()
    @Published var records: [UploadRecord] = []
    @Published var progress: [UUID: Double] = [:]
    @Published var message = "准备好上传你的第一张图片"
    @Published var error: String?
    @Published var preparing = false
    @Published var hasCredentials = false
    @Published var showSettings = false
    @Published var selection: Set<UUID> = []
    @Published var search = ""
    @Published var filter = "全部"
    @Published var storageHealthy = true
    @Published var compactMode = false
    @Published private(set) var showInDock = UserDefaults.standard.object(forKey: "showInDock") as? Bool ?? true
    let repository: Repository
    let hotkeys = HotkeyManager()
    private var worker: Task<Void, Never>?
    private var activeID: UUID?
    private var announcedBatches: Set<UUID> = []
    private let service = QiniuService()
    private let credentialSession = CredentialSession()
    var openWindow: (() -> Void)?
    var openMiniWindow: (() -> Void)?
    var busy: Bool { preparing || records.contains { $0.state == .waiting || $0.state == .uploading } }
    var successful: [UploadRecord] { records.filter { $0.state == .succeeded } }
    var visible: [UploadRecord] {
        records.filter { r in
            (filter == "全部" || (filter == "已上传" && r.state == .succeeded) || (filter == "待处理" && r.state != .succeeded)) &&
            (search.isEmpty || r.name.localizedCaseInsensitiveContains(search) || r.key.localizedCaseInsensitiveContains(search))
        }.sorted { $0.createdAt > $1.createdAt }
    }

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LeafImage")
        do { repository = try Repository(root: root) }
        catch { fatalError("无法创建 PicNest 数据目录：\(error.localizedDescription)") }
        do {
            config = try repository.read(Configuration.self, name: "settings.json", default: Configuration())
            records = Repository.recover(try repository.read([UploadRecord].self, name: "history.json", default: []))
            try repository.write(records, name: "history.json")
        } catch {
            storageHealthy = false
            self.error = "本地数据读取失败，已停止写入以保留原文件。请检查 \(root.path)：\(error.localizedDescription)"
        }
        do { hasCredentials = try Keychain.containsCredentials() }
        catch { self.error = error.localizedDescription }
        hotkeys.action = { [weak self] in self?.uploadClipboard() }
        do { try hotkeys.register(config) } catch { self.error = error.localizedDescription }
        announcedBatches = Set(records.map(\.batchID))
        if !hasCredentials || config.bucket.isEmpty { message = "先连接七牛云，再开始上传" }
        else if !records.isEmpty { message = "就绪 · 可以粘贴或拖入图片" }
    }

    func presentError(_ error: Error) { self.error = error.localizedDescription; message = error.localizedDescription }

    @discardableResult func setShowInDock(_ visible: Bool) -> Bool {
        guard NSApp.setActivationPolicy(visible ? .regular : .accessory) else { return false }
        showInDock = visible
        UserDefaults.standard.set(visible, forKey: "showInDock")
        return true
    }
    @discardableResult func persist() -> Bool {
        guard storageHealthy else { return false }
        do { try repository.write(records, name: "history.json"); return true }
        catch { storageHealthy = false; presentError(LeafError.message("保存历史失败，已暂停新上传以保护记录：\(error.localizedDescription)")); return false }
    }

    func save(config draft: Configuration, accessKey: String, secretKey: String) throws {
        guard storageHealthy else { throw LeafError.message("请先解决本地数据读取问题。") }
        guard !busy else { throw LeafError.message("请等待当前上传完成或取消后，再保存设置。") }
        let valid = try draft.validated()
        let credentials = Credentials(accessKey: accessKey.trimmingCharacters(in: .whitespacesAndNewlines), secretKey: secretKey.trimmingCharacters(in: .whitespacesAndNewlines))
        let keepExisting = credentials.accessKey.isEmpty && credentials.secretKey.isEmpty && hasCredentials
        guard keepExisting || credentials.isValid else { throw LeafError.message("请同时填写 AccessKey 和 SecretKey；已有密钥时，两项留空即可保留。") }
        let previous = config
        do { try hotkeys.register(valid) } catch { try? hotkeys.register(previous); throw error }
        do {
            if !keepExisting { try credentialSession.save(credentials) }
            try repository.write(valid, name: "settings.json")
        } catch { try? hotkeys.register(previous); throw error }
        config = valid; hasCredentials = true; message = "设置已保存，可以开始上传"
    }

    func uploadClipboard() {
        error = nil
        do { enqueue(try Clipboard.images()) } catch {
            presentError(error)
            if compactMode { openMiniWindow?() } else { openWindow?() }
        }
    }

    func acceptDroppedImages(_ providers: [NSItemProvider]) -> Bool {
        guard !preparing else { return false }
        Task {
            var urls: [URL] = []
            for provider in providers {
                let url: URL? = await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                        if let data = item as? Data { continuation.resume(returning: URL(dataRepresentation: data, relativeTo: nil)) }
                        else if let url = item as? URL { continuation.resume(returning: url) }
                        else { continuation.resume(returning: nil) }
                    }
                }
                if let url { urls.append(url) }
            }
            if urls.isEmpty { presentError(LeafError.message("无法读取拖入的文件，请通过“选择文件”上传。")) }
            else { enqueue(urls.map(SourceImage.file)) }
        }
        return true
    }
    func chooseImages() {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = true; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]; panel.message = "选择要上传到七牛云的图片"; panel.prompt = "上传图片"
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] result in
            if result == .OK { Task { @MainActor in self?.enqueue(panel.urls.map(SourceImage.file)) } }
        }
    }

    func enqueue(_ sources: [SourceImage], isTest: Bool = false) {
        error = nil
        guard storageHealthy else { presentError(LeafError.message("本地数据不可写，暂时无法上传。")); return }
        guard !preparing else { message = "正在准备图片，请稍候再添加"; return }
        let snapshot: Configuration
        do {
            snapshot = try config.validated()
            guard hasCredentials else { throw LeafError.message("请先在设置中填写七牛云密钥。") }
        } catch { message = error.localizedDescription; showSettings = true; openWindow?(); return }
        guard !sources.isEmpty else { return }
        guard sources.count <= 100 else { presentError(LeafError.message("一次最多上传 100 张图片。")); return }
        preparing = true; message = "正在准备 \(sources.count) 张图片…"
        let batchID = UUID()
        Task {
            do {
                message = "正在读取七牛密钥；如有系统授权提示，请在系统窗口中处理"
                guard try await credentialSession.load(retryAfterFailure: true)?.isValid == true else {
                    throw LeafError.message("未找到有效的七牛密钥，请在设置中重新填写。")
                }
            } catch {
                preparing = false; presentError(error); return
            }
            message = "正在准备 \(sources.count) 张图片…"
            var failures: [String] = []
            var newRecords: [UploadRecord] = []
            for (order, source) in sources.enumerated() {
                do {
                    let prepared = try await Task.detached(priority: .userInitiated) { try ImageProcessor.prepare(data: source.read(), config: snapshot) }.value
                    let testPrefix = [snapshot.prefix, "leafimage-test"].filter { !$0.isEmpty }.joined(separator: "/")
                    let key = LinkBuilder.objectKey(prefix: isTest ? testPrefix : snapshot.prefix, extension: prepared.ext)
                    let record = UploadRecord(batchID: batchID, order: order, name: source.name, key: key, config: snapshot, mime: prepared.mime, bytes: prepared.data.count, isTest: isTest)
                    do {
                        try prepared.data.write(to: repository.staged(record.id), options: .atomic)
                        try prepared.thumbnail.write(to: repository.thumbnail(record.id), options: .atomic)
                        newRecords.append(record)
                    } catch { repository.removeFiles(record.id); throw error }
                } catch { failures.append("\(source.name)：\(error.localizedDescription)") }
            }
            records.append(contentsOf: newRecords)
            preparing = false
            if persist() { startWorker() }
            if !failures.isEmpty { self.error = failures.prefix(5).joined(separator: "\n") + (failures.count > 5 ? "\n另有 \(failures.count - 5) 项失败" : "") }
        }
    }

    private func startWorker() {
        guard worker == nil, storageHealthy, let record = records.first(where: { $0.state == .waiting }) else { return }
        activeID = record.id
        worker = Task {
            await upload(record.id)
            worker = nil; activeID = nil
            finishBatch(record.batchID)
            startWorker()
        }
    }

    private func upload(_ id: UUID) async {
        guard let index = records.firstIndex(where: { $0.id == id }), records[index].state == .waiting else { return }
        records[index].state = .uploading; records[index].message = nil; progress[id] = 0
        guard persist() else { return }
        let record = records[index]
        message = "正在上传 \(record.name)"
        do {
            guard let credentials = try await credentialSession.load(), credentials.isValid else { throw LeafError.message("未找到七牛云凭据，请打开设置。") }
            let result = try await service.upload(file: repository.staged(id), record: record, credentials: credentials) { [weak self] value in
                Task { @MainActor in self?.progress[id] = value }
            }
            guard let i = records.firstIndex(where: { $0.id == id }) else { return }
            records[i].state = .succeeded; records[i].hash = result.hash; progress[id] = 1
            if persist() { repository.removeStaged(id) }
            if record.isTest, let url = URL(string: record.url) {
                do {
                    try await service.checkPublicURL(url)
                    records[i].message = "连接测试通过：上传成功，图片域名可访问。"
                } catch { records[i].message = "上传已成功；域名检查未通过：\(error.localizedDescription)" }
                message = records[i].message ?? "测试完成"
                persist(); notify(message)
            }
        } catch {
            guard let i = records.firstIndex(where: { $0.id == id }) else { return }
            let cancelled = Task.isCancelled || (error as? URLError)?.code == .cancelled
            records[i].state = cancelled ? .cancelled : .failed
            records[i].message = cancelled ? "已停止上传；若服务端已收到文件，云端可能仍保留该图片。" : error.localizedDescription
            progress[id] = nil; persist()
            if record.isTest { message = records[i].message ?? "连接测试失败"; notify(message) }
        }
    }

    private func finishBatch(_ id: UUID) {
        let batch = records.filter { $0.batchID == id }
        guard !batch.isEmpty, !batch.contains(where: { $0.state == .waiting || $0.state == .uploading }), !announcedBatches.contains(id) else { return }
        announcedBatches.insert(id)
        if batch.allSatisfy(\.isTest) { return }
        let successes = batch.filter { $0.state == .succeeded }.sorted { $0.order < $1.order }
        let failed = batch.count - successes.count
        let copied = config.autoCopy && !successes.isEmpty
        if copied { Clipboard.write(successes.map { LinkBuilder.make(url: $0.url, name: $0.name, format: config.format) }.joined(separator: "\n")) }
        message = "\(successes.count) 张上传成功" + (failed > 0 ? "，\(failed) 张未完成" : "") + (copied ? " · 链接已复制" : "")
        notify(message)
    }

    func cancel(_ id: UUID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        if activeID == id { worker?.cancel() }
        else if records[i].state == .waiting { records[i].state = .cancelled; persist(); finishBatch(records[i].batchID) }
    }

    func retry(_ id: UUID, newKey: Bool = false) {
        guard storageHealthy, let i = records.firstIndex(where: { $0.id == id }), records[i].state == .failed || records[i].state == .cancelled else { return }
        guard FileManager.default.fileExists(atPath: repository.staged(id).path) else { presentError(LeafError.message("待上传副本已丢失，请重新选择原图片。")); return }
        // Retry retains object identity by default; region and credentials may be corrected in settings.
        guard records[i].bucket == config.bucket else { presentError(LeafError.message("这个任务属于空间 \(records[i].bucket)。请恢复对应空间配置后重试。")); return }
        if newKey { records[i].key = LinkBuilder.objectKey(prefix: config.prefix, extension: (records[i].key as NSString).pathExtension) }
        records[i].region = config.region; records[i].domain = config.domain
        records[i].state = .waiting; records[i].message = nil
        credentialSession.allowRetry()
        announcedBatches.remove(records[i].batchID)
        if persist() { startWorker() }
    }

    func copy(_ items: [UploadRecord], format: LinkFormat? = nil, useCurrentDomain: Bool = false) {
        let ordered = items.filter { $0.state == .succeeded }.sorted { $0.createdAt < $1.createdAt }
        guard !ordered.isEmpty else { return }
        do {
            let links = try ordered.map { record in
                let url = useCurrentDomain ? try LinkBuilder.url(domain: config.domain, key: record.key) : record.url
                return LinkBuilder.make(url: url, name: record.name, format: format ?? config.format)
            }
            Clipboard.write(links.joined(separator: "\n")); message = "已复制 \(links.count) 个链接"
        } catch { presentError(error) }
    }

    func remove(_ ids: Set<UUID>) {
        let eligible = records.filter { ids.contains($0.id) && $0.state != .waiting && $0.state != .uploading }
        let before = records
        let removal = Set(eligible.map(\.id))
        records.removeAll { removal.contains($0.id) }
        if persist() { eligible.forEach { repository.removeFiles($0.id) }; selection.subtract(removal); message = "已移除本地记录，云端图片保留" }
        else { records = before }
    }

    func testConnection() {
        let image = NSImage(size: NSSize(width: 128, height: 128))
        image.lockFocus(); NSColor.systemGreen.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 128, height: 128), xRadius: 28, yRadius: 28).fill()
        ("PicNest" as NSString).draw(at: NSPoint(x: 22, y: 47), withAttributes: [.font: NSFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: NSColor.white]); image.unlockFocus()
        guard let tiff = image.tiffRepresentation else { return }
        enqueue([SourceImage(name: "PicNest 连接测试.png", url: nil, data: tiff)], isTest: true)
    }

    func notify(_ title: String) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent(); content.title = "PicNest"; content.body = title
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
