import XCTest
import AppKit
@testable import LeafImage

final class PasteTests: XCTestCase {
    @MainActor func testMiniWindowPasteStaysInMiniAndCanBeReusedAfterClosing() async {
        _ = NSApplication.shared
        let main = ImagePasteWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        let mini = MiniUploadWindow(pinned: true, frameName: nil)
        let content = NSView()
        mini.contentView = content
        var mainUploads = 0
        var miniUploads = 0
        main.uploadClipboard = { mainUploads += 1 }
        mini.uploadClipboard = { miniUploads += 1 }
        XCTAssertTrue(mini.canBecomeKey)
        XCTAssertTrue(content.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        XCTAssertEqual(miniUploads, 1)
        XCTAssertEqual(mainUploads, 0)
        XCTAssertEqual(mini.level, .floating)
        mini.setPinned(false)
        XCTAssertEqual(mini.level, .normal)
        XCTAssertFalse(mini.collectionBehavior.contains(.canJoinAllSpaces))
        mini.close()
        XCTAssertTrue(content.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        XCTAssertEqual(miniUploads, 2)
        XCTAssertEqual(mainUploads, 0)
    }

    @MainActor func testPasteInMainContentReachesUploadWindow() async {
        _ = NSApplication.shared
        let window = ImagePasteWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        let content = NSView()
        window.contentView = content
        var uploads = 0
        window.uploadClipboard = { uploads += 1 }
        XCTAssertTrue(content.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        XCTAssertEqual(uploads, 1)
        window.canUploadClipboard = { false }
        _ = content.tryToPerform(#selector(NSText.paste(_:)), with: nil)
        XCTAssertEqual(uploads, 1, "Preparing or settings must block fallback uploads")
    }

    @MainActor func testTextEditorHandlesPasteBeforeWindow() async {
        _ = NSApplication.shared
        let window = ImagePasteWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
        let editor = PasteTrackingTextView()
        window.contentView = editor
        var uploads = 0
        window.uploadClipboard = { uploads += 1 }
        XCTAssertTrue(editor.tryToPerform(#selector(NSText.paste(_:)), with: nil))
        XCTAssertEqual(editor.pastes, 1)
        XCTAssertEqual(uploads, 0, "Pasting in a text field must not upload")
    }

    @MainActor func testPNGAndTIFFScreenshotInputs() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus(); NSColor.systemGreen.setFill(); NSBezierPath(rect: NSRect(x: 0, y: 0, width: 4, height: 4)).fill(); image.unlockFocus()
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        for (type, data) in [(NSPasteboard.PasteboardType.png, png), (.tiff, tiff)] {
            board.clearContents(); board.setData(data, forType: type)
            let sources = try Clipboard.images(from: board)
            XCTAssertEqual(sources.count, 1)
            XCTAssertNil(sources[0].url)
            XCTAssertEqual(try sources[0].read(), data)
        }
    }

    @MainActor func testCopiedFilesAndPlainTextClipboard() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let urls = [URL(fileURLWithPath: "/tmp/first.png"), URL(fileURLWithPath: "/tmp/second.jpg")]
        board.writeObjects(urls.map { $0 as NSURL })
        XCTAssertEqual(try Clipboard.images(from: board).compactMap(\.url), urls)
        board.clearContents(); board.setString("ordinary text", forType: .string)
        XCTAssertThrowsError(try Clipboard.images(from: board))
    }
}

@MainActor private final class PasteTrackingTextView: NSTextView {
    var pastes = 0
    override func paste(_ sender: Any?) { pastes += 1 }
}
