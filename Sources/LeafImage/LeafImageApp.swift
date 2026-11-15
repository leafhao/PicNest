import SwiftUI
import AppKit
import UserNotifications

extension AppModel { static let shared = AppModel() }

@main struct LeafImageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared
    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            Group {
                if model.busy { Image(systemName: "arrow.up.circle") }
                else { Image(nsImage: PicNestArtwork.menuImage) }
            }.accessibilityLabel("PicNest")
        }.menuBarExtraStyle(.window)
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("设置…") { model.openWindow?(); model.showSettings = true }.keyboardShortcut(",")
                }
                CommandMenu("文件") {
                    Button("上传图片…") { model.chooseImages() }.keyboardShortcut("o")
                    Button("打开主窗口") { model.openWindow?() }.keyboardShortcut("1")
                    Button("打开迷你窗口") { model.openMiniWindow?() }.keyboardShortcut("2")
                    Button("关闭窗口") { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
                }
            }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: NSWindow?
    var miniWindow: MiniUploadWindow?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = AppModel.shared
        model.openWindow = { [weak self] in self?.showMainWindow() }
        model.openMiniWindow = { [weak self] in self?.showMiniWindow() }
        UNUserNotificationCenter.current().delegate = self
        model.setShowInDock(model.showInDock)
        if model.showInDock { showMainWindow() }
    }
    func showMainWindow() {
        AppModel.shared.compactMode = false
        miniWindow?.orderOut(nil)
        if window == nil {
            let window = ImagePasteWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 740), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.uploadClipboard = { AppModel.shared.uploadClipboard() }
            window.canUploadClipboard = { !AppModel.shared.preparing && !AppModel.shared.showSettings }
            window.title = "PicNest"; window.titlebarAppearsTransparent = true; window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 940, height: 660)
            window.contentView = NSHostingView(rootView: MainView(model: AppModel.shared))
            window.setFrameAutosaveName("LeafImageMainWindow"); window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    func showMiniWindow() {
        // Keep an open settings sheet or alert intact until it is dismissed.
        guard window?.attachedSheet == nil else { showMainWindow(); return }
        if miniWindow == nil {
            let pinned = UserDefaults.standard.object(forKey: "miniAlwaysOnTop") as? Bool ?? true
            let mini = MiniUploadWindow(pinned: pinned)
            mini.uploadClipboard = { AppModel.shared.uploadClipboard() }
            mini.canUploadClipboard = { !AppModel.shared.preparing && !AppModel.shared.showSettings }
            mini.contentView = NSHostingView(rootView: MiniUploadView(model: AppModel.shared, pinChanged: { [weak mini] pinned in mini?.setPinned(pinned) }))
            miniWindow = mini
        }
        AppModel.shared.compactMode = true
        window?.orderOut(nil)
        miniWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if AppModel.shared.compactMode { showMiniWindow() } else { showMainWindow() }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func application(_ application: NSApplication, open urls: [URL]) { showMainWindow(); AppModel.shared.enqueue(urls.map(SourceImage.file)) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if AppModel.shared.busy {
            let alert = NSAlert(); alert.messageText = "还有图片正在处理"; alert.informativeText = "现在退出会中断上传。已经加入队列的任务会保留，重新打开后可以手动重试。"; alert.addButton(withTitle: "继续上传"); alert.addButton(withTitle: "退出")
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        }
        return .terminateNow
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner]) }
}
