import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

public struct PreparedImage {
    public let data: Data
    public let thumbnail: Data
    public let ext: String
    public let mime: String
}

public enum ImageProcessor {
    public static let maxBytes = 50 * 1024 * 1024

    public static func prepare(data: Data, config: Configuration) throws -> PreparedImage {
        guard !data.isEmpty, data.count <= maxBytes else { throw LeafError.message("图片为空或超过 50 MB，请先缩小文件。") }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let typeID = CGImageSourceGetType(source),
              let type = UTType(typeID as String), type.conforms(to: .image),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, Double(width) * Double(height) <= 100_000_000 else {
            throw LeafError.message("无法读取图片，或图片超过 1 亿像素。支持 PNG、JPEG、GIF、WebP、HEIC、TIFF 和 BMP。")
        }
        let allowed: Set<String> = ["public.png", "public.jpeg", "com.compuserve.gif", "org.webmproject.webp", "public.heic", "public.heif", "public.tiff", "com.microsoft.bmp"]
        guard allowed.contains(type.identifier) else { throw LeafError.message("不支持这种图片格式，请转换为 PNG 或 JPEG。") }
        func image(maxSize: Int) throws -> CGImage {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxSize, kCGImageSourceShouldCacheImmediately: true]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw LeafError.message("图片解码失败。") }
            return image
        }
        let thumbnail = try encode(image(maxSize: 320), type: .png, quality: 1)
        let animated = type == .gif || (["public.png", "org.webmproject.webp"].contains(type.identifier) && CGImageSourceGetCount(source) > 1)
        let needsPortableFormat = !["public.png", "public.jpeg", "com.compuserve.gif", "org.webmproject.webp"].contains(type.identifier)
        let shouldResize = config.resize && max(width, height) > config.maxDimension
        let shouldCompress = config.jpegCompression && type == .jpeg
        if !animated && (needsPortableFormat || shouldResize || shouldCompress) {
            let target: UTType = type == .jpeg ? .jpeg : .png
            let processed = try image(maxSize: shouldResize ? config.maxDimension : max(width, height))
            let output = try encode(processed, type: target, quality: config.jpegCompression ? config.jpegQuality : 0.95)
            guard output.count <= maxBytes else { throw LeafError.message("转换后的图片超过 50 MB，请启用限制尺寸。") }
            return PreparedImage(data: output, thumbnail: thumbnail, ext: target == .jpeg ? "jpg" : "png", mime: target.preferredMIMEType!)
        }
        return PreparedImage(data: data, thumbnail: thumbnail, ext: type == .jpeg ? "jpg" : (type.preferredFilenameExtension ?? "png"), mime: type.preferredMIMEType ?? "image/png")
    }

    public static func encode(_ image: CGImage, type: UTType, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { throw LeafError.message("无法创建图片。") }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw LeafError.message("无法保存图片。") }
        return data as Data
    }
}
