import SwiftUI
import AppKit
import Carbon
import ServiceManagement
import UserNotifications
import LeafImageCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Configuration()
    @State private var accessKey = ""
    @State private var secretKey = ""
    @State private var issue: String?
    @State private var tab = 0
    @State private var launchAtLogin = false
    @State private var confirmTest = false
    @State private var notificationStatus = "开启系统通知"
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("设置").font(.title2.bold())
                    Text("连接存储，让上传顺手一点。").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(nsImage: PicNestArtwork.image(size: 40)).accessibilityLabel("PicNest")
            }.padding(24)
            // Explicitly size the navigation independently of each Form's intrinsic
            // width. Native TabView can collapse its tab labels on newer macOS.
            HStack(spacing: 4) {
                settingsTab("七牛云", icon: "externaldrive.badge.icloud", index: 0)
                settingsTab("上传与链接", icon: "arrow.up.doc", index: 1)
                settingsTab("通用", icon: "slider.horizontal.3", index: 2)
            }
            .padding(4)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .fixedSize()
            .padding(.bottom, 12)
            Group {
                switch tab {
                case 1: uploading
                case 2: general
                default: connection
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            if let issue { Text(issue).font(.caption).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 8).textSelection(.enabled) }
            HStack {
                Button("保存并测试连接…") {
                    if save(close: false) { confirmTest = true }
                }.disabled(model.busy)
                Spacer()
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存设置") { _ = save(close: true) }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }.padding(24)
        }.frame(width: 640, height: 660)
            .onAppear {
                draft = model.config
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
            .confirmationDialog("上传一张测试图片？", isPresented: $confirmTest, titleVisibility: .visible) {
                Button("上传测试图") { dismiss(); model.testConnection() }
                Button("取消", role: .cancel) {}
            } message: { Text("将生成一张小图片，上传至七牛云的 leafimage-test 子目录，并检查访问域名。测试图会保留在云端和上传记录中。") }
    }

    private func settingsTab(_ title: String, icon: String, index: Int) -> some View {
        Button { tab = index } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: tab == index ? .semibold : .regular))
                .fixedSize()
                .frame(width: 148, height: 34)
                .foregroundStyle(tab == index ? Color.accentColor : Color.secondary)
                .background(tab == index ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityValue(tab == index ? "已选中" : "未选中")
        .accessibilityIdentifier("settings-tab-\(index)")
    }

    private var connection: some View {
        Form {
            Section {
                TextField("空间名称", text: $draft.bucket, prompt: Text("Bucket 名称"))
                Picker("存储区域", selection: $draft.region) { ForEach(Region.allCases) { Text($0.label).tag($0) } }
                TextField("访问域名", text: $draft.domain, prompt: Text("https://images.example.com"))
                TextField("目录前缀", text: $draft.prefix, prompt: Text("notes"))
            } header: { Text("存储空间") } footer: {
                Text(draft.domain.lowercased().hasPrefix("http://") ? "当前使用 HTTP 图片链接；上传到七牛仍使用 HTTPS。域名证书就绪后，可在这里改为 HTTPS。" : "使用已绑定七牛云的公开访问域名。若使用 HTTPS，域名需要有效证书；上传地址由存储区域决定。")
            }
            Section {
                if model.hasCredentials { Label("七牛密钥已保存", systemImage: "checkmark.shield").foregroundStyle(.secondary) }
                SecureField("AccessKey", text: $accessKey, prompt: Text(model.hasCredentials ? "留空保留已保存的密钥" : "填写七牛 AccessKey"))
                SecureField("SecretKey", text: $secretKey, prompt: Text(model.hasCredentials ? "留空保留已保存的密钥" : "填写七牛 SecretKey"))
            } header: { Text("访问凭据") } footer: { Text("打开设置不会读取密钥。修改密钥时请同时填写两项；密钥保存在本机钥匙串中，本次运行授权后会暂存于内存。App 不接收 Mac 登录密码。") }
            Section {
                Link("打开七牛控制台 ↗", destination: URL(string: "https://portal.qiniu.com/kodo/bucket")!)
            }
        }.formStyle(.grouped)
    }

    private var uploading: some View {
        Form {
            Section {
                Picker("默认链接格式", selection: $draft.format) { ForEach(LinkFormat.allCases) { Text($0.rawValue).tag($0) } }
                Toggle("上传完成后自动复制链接", isOn: $draft.autoCopy)
                Text("批量上传会按选择顺序复制成功项，每行一个链接。失败项可单独重试。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("链接输出") }
            Section {
                Toggle("限制图片最长边", isOn: $draft.resize)
                if draft.resize { Picker("最长边", selection: $draft.maxDimension) { ForEach([1280, 1920, 2560, 3840, 4096], id: \.self) { Text("\($0) px").tag($0) } } }
                Toggle("压缩 JPEG 图片", isOn: $draft.jpegCompression)
                if draft.jpegCompression {
                    HStack { Text("质量"); Slider(value: $draft.jpegQuality, in: 0.3...1, step: 0.05); Text("\(Int(draft.jpegQuality * 100))%").monospacedDigit().frame(width: 36) }
                }
            } header: { Text("图片处理") } footer: { Text("默认保留 PNG、JPEG、GIF 和 WebP 原图。HEIC、TIFF、BMP 转为 PNG，便于笔记显示。GIF 和其他动画不缩放、不压缩；透明图片保持透明。") }
            Section {
                Text("\(draft.prefix.isEmpty ? "" : draft.prefix + "/")2026/11/唯一文件名.png").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            } header: { Text("命名示例") } footer: { Text("文件名自动生成，不覆盖已有图片；Markdown 图片说明使用原文件名。") }
        }.formStyle(.grouped)
    }

    private var general: some View {
        Form {
            Section {
                Toggle("在 Dock 中显示", isOn: Binding(get: { model.showInDock }, set: { visible in
                    if !model.setShowInDock(visible) { issue = "无法更改 Dock 显示状态，请重试。" }
                }))
                .accessibilityIdentifier("show-in-dock")
            } header: { Text("应用显示（即时生效）") } footer: {
                Text("关闭后仅保留菜单栏入口，也不出现在 ⌘Tab 中。下次启动时静默驻留菜单栏；仍可从菜单栏打开主窗口、迷你窗口和设置。")
            }
            Section {
                Toggle("启用全局上传快捷键", isOn: $draft.hotkeyEnabled)
                HStack {
                    Text("上传剪贴板图片")
                    Spacer()
                    ShortcutRecorder(code: $draft.hotkeyCode, modifiers: $draft.hotkeyModifiers, label: $draft.hotkeyLabel, recordingChanged: { recording in
                        var config = model.config
                        if recording { config.hotkeyEnabled = false }
                        do { try model.hotkeys.register(config) } catch { issue = error.localizedDescription }
                    }).frame(width: 180, height: 30).disabled(!draft.hotkeyEnabled)
                }
                Text("点击快捷键框后按下新组合。至少包含 Command 或 Control；按 Esc 取消。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("快捷键") }
            Section {
                Toggle("登录时启动 PicNest", isOn: $launchAtLogin).onChange(of: launchAtLogin) { value in
                    do {
                        if value && SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
                        else if !value && SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
                        if SMAppService.mainApp.status == .requiresApproval { issue = "请在系统设置 → 通用 → 登录项中允许 PicNest。" }
                    } catch { issue = error.localizedDescription; launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
                Button(notificationStatus) {
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
                        DispatchQueue.main.async {
                            if let error { issue = error.localizedDescription }
                            else { notificationStatus = granted ? "系统通知已开启" : "未开启通知（可在系统设置中更改）" }
                        }
                    }
                }
            } header: { Text("系统集成（即时生效）") }
            Section {
                Button("打开本地数据目录") { NSWorkspace.shared.open(model.repository.root) }
                Text("记录和缩略图保存在本机。成功上传后清理待上传副本；失败或取消的副本保留到重试或移除记录。移除记录不会删除七牛云图片。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("本地数据") }
        }.formStyle(.grouped)
    }

    private func save(close: Bool) -> Bool {
        do {
            try model.save(config: draft, accessKey: accessKey, secretKey: secretKey)
            issue = "设置已保存"
            if close { dismiss() }
            return true
        } catch { issue = error.localizedDescription; return false }
    }


}

struct ShortcutRecorder: NSViewRepresentable {
    @Binding var code: UInt32
    @Binding var modifiers: UInt32
    @Binding var label: String
    var recordingChanged: (Bool) -> Void
    func makeNSView(context: Context) -> ShortcutButton { ShortcutButton() }
    func updateNSView(_ view: ShortcutButton, context: Context) {
        if !view.recording { view.title = label }
        view.changed = { key, mods, text in code = key; modifiers = mods; label = text }
        view.recordingChanged = recordingChanged
    }
    static func dismantleNSView(_ nsView: ShortcutButton, coordinator: ()) { nsView.stop() }
}

final class ShortcutButton: NSButton {
    var recording = false
    var oldTitle = ""
    var monitor: Any?
    var changed: ((UInt32, UInt32, String) -> Void)?
    var recordingChanged: ((Bool) -> Void)?
    override init(frame: NSRect) { super.init(frame: frame); bezelStyle = .rounded; target = self; action = #selector(beginRecording) }
    required init?(coder: NSCoder) { fatalError() }
    @objc func beginRecording() {
        if recording { stop(); return }
        oldTitle = title; recording = true; title = "请按下组合键…"
        recordingChanged?(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { self.stop(); return nil }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains(.command) || flags.contains(.control), let characters = event.charactersIgnoringModifiers, !characters.isEmpty else { NSSound.beep(); return nil }
            var mods: UInt32 = 0; var text = ""
            if flags.contains(.control) { mods |= UInt32(controlKey); text += "⌃" }
            if flags.contains(.option) { mods |= UInt32(optionKey); text += "⌥" }
            if flags.contains(.shift) { mods |= UInt32(shiftKey); text += "⇧" }
            if flags.contains(.command) { mods |= UInt32(cmdKey); text += "⌘" }
            let keyName = event.keyCode == 49 ? "Space" : characters.uppercased()
            text += keyName
            self.changed?(UInt32(event.keyCode), mods, text)
            self.oldTitle = text; self.stop(); return nil
        }
    }
    func stop() {
        guard recording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil; recording = false; title = oldTitle; recordingChanged?(false)
    }
    deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
}
