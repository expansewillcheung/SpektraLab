//  FrameImage.swift — a decoded picture as the app passes it about: a `CGImage`, how many of its pixels make a point,
//  and which way up it is.
//
//  A class, so `NSCache` can hold it and identity is cheap to compare; immutable, so any thread may read it. It is a
//  `CGImage` and not an `NSImage`, which has no pixels of its own, may be redrawn at another size, and is not to be
//  shared between threads.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class FrameImage: @unchecked Sendable {
    private let bitmap: CGImage
    let scale: CGFloat
    let imageOrientation: Image.Orientation

    init(cgImage: CGImage, scale: CGFloat = 1, orientation: Image.Orientation = .up) {
        bitmap = cgImage
        self.scale = max(scale, 0.01)
        imageOrientation = orientation
    }

    /// A picture file, or nil where it is none.
    convenience init?(contentsOfFile path: String) {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(cgImage: image)
    }

    convenience init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(cgImage: image)
    }

    /// A picture of the asset catalogue.
    convenience init?(named name: String) {
        guard let image = NSImage(named: name) else { return nil }
        let widest = image.representations.map(\.pixelsWide).max() ?? 0
        let k = image.size.width > 0 && widest > 0 ? CGFloat(widest) / image.size.width : 1
        var rect = CGRect(x: 0, y: 0, width: image.size.width * k, height: image.size.height * k)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        self.init(cgImage: cg, scale: k)
    }

    /// Optional as the callers read it; there always is one.
    var cgImage: CGImage? { bitmap }

    /// In points, upright.
    var size: CGSize {
        let w = CGFloat(bitmap.width) / scale, h = CGFloat(bitmap.height) / scale
        switch imageOrientation {
        case .left, .leftMirrored, .right, .rightMirrored: return CGSize(width: h, height: w)
        default: return CGSize(width: w, height: h)
        }
    }

    func pngData() -> Data? { encoded(as: .png) }
    func jpegData(compressionQuality quality: CGFloat) -> Data? {
        encoded(as: .jpeg, [kCGImageDestinationLossyCompressionQuality: quality])
    }

    private func encoded(as type: UTType, _ options: [CFString: Any] = [:]) -> Data? {
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, bitmap, options as CFDictionary)
        return CGImageDestinationFinalize(out) ? data as Data : nil
    }
}

/// Equal is the same picture object (`StockPreviewState`).
extension FrameImage: Equatable {
    static func == (a: FrameImage, b: FrameImage) -> Bool { a === b }
}

extension Image {
    init(frame image: FrameImage) {
        self.init(decorative: image.cgImage!, scale: image.scale, orientation: image.imageOrientation)
    }
}

/// A bitmap drawn by hand: y runs down from the top left, in points of `scale` pixels, and AppKit's own drawing
/// (`NSString.draw`, `NSColor.setFill`, `NSBezierPath`) goes into it. Any thread.
enum BitmapCanvas {
    static func image(size: CGSize, scale: CGFloat = 1, opaque: Bool = false,
                      space: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!,
                      _ draw: (CGContext) -> Void) -> CGImage? {
        let w = Int((size.width * scale).rounded()), h = Int((size.height * scale).rounded())
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                               space: space, bitmapInfo: alpha.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        draw(ctx)
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }
}

extension CGContext {
    /// `image` upright in `rect` of a context whose y runs down (`BitmapCanvas`).
    func drawUpright(_ image: CGImage, in rect: CGRect) {
        saveGState()
        translateBy(x: rect.minX, y: rect.maxY)
        scaleBy(x: 1, y: -1)
        draw(image, in: CGRect(origin: .zero, size: rect.size))
        restoreGState()
    }
}
