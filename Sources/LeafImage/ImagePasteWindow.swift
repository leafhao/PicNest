import AppKit

/// Handle the standard Edit > Paste action after the first responder has had
/// its chance. Text and secure fields retain their native paste behavior.
@MainActor class ImagePasteWindow: NSWindow {
    var uploadClipboard: (() -> Void)?
    var canUploadClipboard: () -> Bool = { true }

    @objc func paste(_ sender: Any?) {
        guard attachedSheet == nil, NSApp.modalWindow == nil, canUploadClipboard() else { return }
        uploadClipboard?()
    }
}

@MainActor final class MiniUploadWindow: ImagePasteWindow {
    static let contentSize = NSSize(width: 340, height: 366)

    init(pinned: Bool, frameName: String? = "LeafImageMiniWindow") {
        super.init(contentRect: NSRect(origin: .zero, size: Self.contentSize), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        title = "PicNest Mini"
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        animationBehavior = .utilityWindow
        setPinned(pinned)
        if let frameName {
            setFrameAutosaveName(frameName)
            if !setFrameUsingName(frameName) { center() }
        }
        setContentSize(Self.contentSize)
    }

    func setPinned(_ pinned: Bool) {
        level = pinned ? .floating : .normal
        collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.fullScreenAuxiliary]
    }
}
