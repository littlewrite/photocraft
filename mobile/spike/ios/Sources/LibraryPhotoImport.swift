import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Picker grants end after copying. Generate an orientation-correct, bounded
/// thumbnail off the main thread; the gallery never decodes the full photo.
func makeLibraryThumbnail(_ url: URL) {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
            kCGImageSourceShouldCacheImmediately: true
          ] as CFDictionary),
          let destination = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: url.path + ".thumb.jpg") as CFURL,
            UTType.jpeg.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(destination, image,
                              [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
    _ = CGImageDestinationFinalize(destination)
}
