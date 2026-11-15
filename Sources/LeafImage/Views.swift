import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LeafImageCore

private let leafGreen = Color(red: 0.19, green: 0.49, blue: 0.35)

struct MainView: View {
    @ObservedObject var model: AppModel
    @State private var targeted = false
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                header
                dropZone.padding(.horizontal, 28).padding(.bottom, 22)
                HStack {
                    Text(model.filter == "全部" ? "上传记录" : model.filter).font(.headline)
                    Text("\(model.visible.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    if !model.selection.isEmpty {
                        Button("复制所选") { model.copy(model.records.filter { model.selection.contains($0.id) }) }
                            .disabled(!model.records.contains { model.selection.contains($0.id) && $0.state == .succeeded })
                        Button("移除记录") { model.remove(model.selection) }.help("仅移除本地记录，云端图片保留")
                    }
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索图片", text: $model.search).textFieldStyle(.plain).frame(width: 140)
                }.padding(.horizontal, 28).padding(.bottom, 12)
                if model.visible.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: model.search.isEmpty ? "photo.stack" : "magnifyingglass").font(.system(size: 36, weight: .light)).foregroundStyle(leafGreen.opacity(0.65))
                        Text(model.search.isEmpty ? "让图片成为笔记的一部分" : "没有找到匹配的图片").font(.headline)
                        Text(model.search.isEmpty ? "上传后，你的图片和链接会出现在这里。" : "试试其他文件名或清除搜索条件。")
                            .foregroundStyle(.secondary).font(.callout)
                    }.frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    List(selection: $model.selection) {
                        ForEach(model.visible) { record in
                            UploadRow(record: record, model: model).tag(record.id).padding(.vertical, 7)
                                .contextMenu {
                                    if record.state == .succeeded {
                                        Button("复制 Markdown") { model.copy([record], format: .markdown) }
                                        Button("复制 URL") { model.copy([record], format: .url) }
                                        Button("复制 HTML") { model.copy([record], format: .html) }
                                        Button("使用当前域名复制") { model.copy([record], useCurrentDomain: true) }
                                        Button("在浏览器中打开") { if let url = URL(string: record.url) { NSWorkspace.shared.open(url) } }
                                    }
                                    if record.state == .failed || record.state == .cancelled {
                                        Button("重试") { model.retry(record.id) }
                                        Button("新建副本重试") { model.retry(record.id, newKey: true) }
                                    }
                                    if record.state == .uploading || record.state == .waiting { Button("取消上传") { model.cancel(record.id) } }
                                    else { Divider(); Button("移除本地记录") { model.remove([record.id]) } }
                                }
                        }
                    }.listStyle(.inset).padding(.horizontal, 16)
                }
                Divider()
                HStack(spacing: 8) {
                    if model.busy { ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14) }
                    else { Circle().fill(leafGreen).frame(width: 6, height: 6) }
                    Text(model.message).font(.caption).lineLimit(1).help(model.message)
                    Spacer()
                    Text(model.config.format.rawValue).font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 28).frame(height: 38)
            }.background(Color(nsColor: .textBackgroundColor))
        }
        .frame(minWidth: 920, minHeight: 620)
        .tint(leafGreen)
        .sheet(isPresented: $model.showSettings) { SettingsView(model: model) }
        .alert("需要留意", isPresented: Binding(get: { model.error != nil && !model.compactMode }, set: { if !$0 && !model.compactMode { model.error = nil } })) {
            Button("知道了") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(nsImage: PicNestArtwork.image(size: 32)).accessibilityLabel("PicNest")
                Text("PicNest").font(.system(size: 20, weight: .semibold, design: .rounded))
            }.padding(.top, 28).padding(.bottom, 8)
            Text("图片入云，灵感入笔记").font(.caption).foregroundStyle(.secondary).padding(.bottom, 34)
            ForEach([("全部", "square.grid.2x2"), ("已上传", "checkmark.circle"), ("待处理", "arrow.triangle.2.circlepath")], id: \.0) { item in
                Button { model.filter = item.0; model.selection.removeAll() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.1).frame(width: 18)
                        Text(item.0)
                        Spacer()
                        if item.0 == "已上传" { Text("\(model.successful.count)").font(.caption.monospacedDigit()) }
                    }.padding(.horizontal, 12).padding(.vertical, 11)
                        .foregroundStyle(model.filter == item.0 ? leafGreen : Color.primary)
                        .background(model.filter == item.0 ? leafGreen.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain).padding(.bottom, 5)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 9) {
                HStack { Circle().fill(model.hasCredentials ? leafGreen : .orange).frame(width: 6, height: 6); Text(model.hasCredentials ? "七牛云 · 已配置" : "七牛云 · 待连接").font(.caption.weight(.medium)) }
                Text(model.config.domain.replacingOccurrences(of: "https://", with: "")).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
            Button { model.showSettings = true } label: { Label("设置", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 14).padding(.horizontal, 12) }.buttonStyle(.plain)
            Text("PicNest \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.system(size: 10)).foregroundStyle(.tertiary).padding(.horizontal, 12).padding(.bottom, 18)
        }.padding(.horizontal, 16).frame(width: 176).background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text("你的图片，随手可用").font(.system(size: 25, weight: .semibold))
                Text("上传到七牛云，复制链接，继续写作。").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button { model.openMiniWindow?() } label: { Image(systemName: "pip.enter").padding(.vertical, 4) }
                .help("打开迷你窗口（⌘2）").accessibilityLabel("打开迷你窗口")
            Button { model.uploadClipboard() } label: { Label("上传剪贴板", systemImage: "clipboard").padding(.vertical, 4) }
                .buttonStyle(.borderedProminent).disabled(model.preparing).help("主窗口按 ⌘V 粘贴上传" + (model.config.hotkeyEnabled ? "；全局快捷键 \(model.config.hotkeyLabel)" : ""))
        }.padding(28)
    }

    private var dropZone: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.up.doc").font(.system(size: 30, weight: .light)).foregroundStyle(leafGreen)
            HStack(spacing: 4) {
                Text(model.preparing ? "正在准备图片…" : "拖放图片到这里，或")
                if !model.preparing { Button("选择文件") { model.chooseImages() }.buttonStyle(.link) }
            }.font(.callout.weight(.medium))
            Text("也可以按 ⌘V，直接粘贴上传截图").font(.callout).foregroundStyle(leafGreen)
            Text("PNG、JPEG、GIF、WebP、HEIC 等 · 单张最大 50 MB")
                .font(.caption).foregroundStyle(.secondary)
            if !model.hasCredentials {
                Button("先连接七牛云 →") { model.showSettings = true }.buttonStyle(.link).font(.caption)
            }
        }.frame(maxWidth: .infinity).frame(height: 168)
            .background(leafGreen.opacity(targeted ? 0.10 : 0.035), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(leafGreen.opacity(targeted ? 0.8 : 0.25), style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
            .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil) }
            .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted) { model.acceptDroppedImages($0) }
    }
}

struct UploadRow: View {
    let record: UploadRecord
    @ObservedObject var model: AppModel
    var stateColor: Color { record.state == .succeeded ? leafGreen : record.state == .failed ? .orange : .secondary }
    var body: some View {
        HStack(spacing: 14) {
            if let image = NSImage(contentsOf: model.repository.thumbnail(record.id)) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 62, height: 62).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8)).clipShape(RoundedRectangle(cornerRadius: 8))
            } else { Image(systemName: "photo").frame(width: 62, height: 62).background(.quaternary, in: RoundedRectangle(cornerRadius: 8)) }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(record.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(record.state.label).font(.system(size: 10, weight: .medium)).foregroundStyle(stateColor).padding(.horizontal, 6).padding(.vertical, 2).background(stateColor.opacity(0.1), in: Capsule())
                }
                if record.state == .uploading { ProgressView(value: model.progress[record.id] ?? 0).frame(maxWidth: 220) }
                else if let message = record.message { Text(message).font(.caption).foregroundStyle(record.state == .succeeded ? Color.secondary : Color.orange).lineLimit(2).help(message) }
                else { Text(record.key).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                HStack(spacing: 10) {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(record.bytes), countStyle: .file))
                    Text(record.createdAt, format: .dateTime.month().day().hour().minute())
                }.font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 8)
            if record.state == .succeeded {
                Button { model.copy([record]) } label: { Image(systemName: "doc.on.doc") }.help("复制链接")
                Button { if let url = URL(string: record.url) { NSWorkspace.shared.open(url) } } label: { Image(systemName: "arrow.up.right") }.help("在浏览器中打开")
            } else if record.state == .failed || record.state == .cancelled {
                Button { model.retry(record.id) } label: { Image(systemName: "arrow.clockwise") }.help("重试上传")
            } else { Button { model.cancel(record.id) } label: { Image(systemName: "xmark") }.help("取消上传") }
        }.buttonStyle(.borderless)
    }
}

struct MenuPanel: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Label { Text("PicNest") } icon: { Image(nsImage: PicNestArtwork.menuImage) }.font(.headline).foregroundStyle(leafGreen); Spacer(); Text(model.config.hotkeyEnabled ? model.config.hotkeyLabel : "").font(.caption).foregroundStyle(.secondary) }
            Button { model.uploadClipboard() } label: { Label("上传剪贴板图片", systemImage: "clipboard").frame(maxWidth: .infinity).padding(.vertical, 5) }.buttonStyle(.borderedProminent).disabled(model.preparing)
            Button { model.chooseImages() } label: { Label("选择图片…", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }
            Divider()
            Text(model.message).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            if let latest = model.successful.last {
                Button { model.copy([latest]) } label: { Label("复制最近上传的链接", systemImage: "link") }.buttonStyle(.plain)
            }
            HStack {
                Button("打开主窗口") { model.openWindow?() }
                Button("迷你窗口") { model.openMiniWindow?() }
                Spacer()
                Button { model.openWindow?(); model.showSettings = true } label: { Image(systemName: "gearshape") }.help("设置")
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }.help("退出")
            }.buttonStyle(.borderless)
        }.padding(18).frame(width: 280).tint(leafGreen)
    }
}
