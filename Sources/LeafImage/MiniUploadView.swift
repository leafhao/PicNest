import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LeafImageCore

struct MiniUploadView: View {
    @ObservedObject var model: AppModel
    @AppStorage("miniAlwaysOnTop") private var pinned = true
    @State private var targeted = false
    let pinChanged: (Bool) -> Void
    private let green = Color(red: 0.19, green: 0.49, blue: 0.35)
    private var active: UploadRecord? { model.records.first { $0.state == .uploading } ?? model.records.first { $0.state == .waiting } }
    private var recentFailure: UploadRecord? {
        guard let last = model.records.last, last.state == .failed || last.state == .cancelled else { return nil }
        return last
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label { Text("快速上传") } icon: { Image(nsImage: PicNestArtwork.menuImage) }.font(.headline).foregroundStyle(green)
                Spacer()
                Button { pinned.toggle() } label: { Image(systemName: pinned ? "pin.fill" : "pin.slash") }
                    .foregroundStyle(pinned ? green : .secondary)
                    .help(pinned ? "取消置顶" : "窗口置顶")
                    .accessibilityLabel(pinned ? "取消置顶" : "窗口置顶")
                Button { model.openWindow?() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .help("返回主窗口（⌘1）").accessibilityLabel("返回主窗口")
            }.buttonStyle(.borderless).frame(height: 24)

            VStack(spacing: 10) {
                Image(systemName: "photo.badge.arrow.down").font(.system(size: 26, weight: .light)).foregroundStyle(green)
                Text(targeted ? "松开即可上传" : "拖入图片，或按 ⌘V").font(.callout.weight(.medium))
                Button { model.uploadClipboard() } label: {
                    Label("上传剪贴板", systemImage: "clipboard").frame(width: 150)
                }.buttonStyle(.borderedProminent).disabled(model.preparing)
            }
            .frame(maxWidth: .infinity).frame(height: 132)
            .background(green.opacity(targeted ? 0.12 : 0.04), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(green.opacity(targeted ? 0.8 : 0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted) { model.acceptDroppedImages($0) }

            status.frame(height: 48)
            Divider()
            HStack(spacing: 10) {
                if let latest = model.successful.last {
                    if let image = NSImage(contentsOf: model.repository.thumbnail(latest.id)) {
                        Image(nsImage: image).resizable().scaledToFit().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 5))
                    } else { Image(systemName: "photo").frame(width: 38, height: 38).foregroundStyle(.secondary) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("最近上传").font(.caption).foregroundStyle(.secondary)
                        Text(latest.name).font(.caption).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    Button { model.copy([latest]) } label: { Image(systemName: "doc.on.doc") }
                        .help("复制最近链接").accessibilityLabel("复制最近链接")
                } else {
                    Image(systemName: "link").foregroundStyle(.secondary)
                    Text("上传后，可在这里复制最近链接").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
            }.buttonStyle(.borderless).frame(height: 38)
            HStack {
                Button("选择图片…") { model.chooseImages() }.buttonStyle(.link).disabled(model.preparing)
                Spacer()
                Text(model.config.format.rawValue).font(.caption).foregroundStyle(.tertiary)
            }.frame(height: 19)
        }
        .padding(16)
        .frame(width: MiniUploadWindow.contentSize.width, height: MiniUploadWindow.contentSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(green)
        .onChange(of: pinned) { pinChanged($0) }
    }

    @ViewBuilder private var status: some View {
        if let error = model.error {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                Text(error).font(.caption).lineLimit(3).help(error).frame(maxWidth: .infinity, alignment: .leading)
                Button { model.error = nil; model.message = "就绪 · 可以粘贴或拖入图片" } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).help("关闭提示")
            }
        } else if let active {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(active.name).font(.caption).lineLimit(1)
                    ProgressView(value: model.progress[active.id] ?? 0)
                }
                Button { model.cancel(active.id) } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless).help("取消当前上传")
            }
        } else {
            HStack(spacing: 8) {
                if model.preparing { ProgressView().controlSize(.small) }
                else { Image(systemName: recentFailure == nil ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(recentFailure == nil ? green : .orange) }
                Text(recentFailure?.message ?? model.message).font(.caption).foregroundStyle(.secondary).lineLimit(3).help(recentFailure?.message ?? model.message).frame(maxWidth: .infinity, alignment: .leading)
                if let failed = recentFailure {
                    Button { model.retry(failed.id) } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.borderless).help("重试最近失败的上传")
                }
            }
        }
    }
}
