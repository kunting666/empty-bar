import AppKit
import CoreGraphics
import ScreenCaptureKit

@MainActor
final class IconCaptureService {
    func capture(windowIDs: [CGWindowID]) async -> [CGWindowID: NSImage] {
        guard !windowIDs.isEmpty else { return [:] }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: false
            )
            let requested = Set(windowIDs)
            let windows = content.windows.filter { requested.contains($0.windowID) }
            var images: [CGWindowID: NSImage] = [:]

            for window in windows {
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let configuration = SCStreamConfiguration()
                configuration.width = max(2, Int(window.frame.width * 2))
                configuration.height = max(2, Int(window.frame.height * 2))
                configuration.showsCursor = false
                configuration.ignoreShadowsSingleWindow = true

                if let image = try? await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: configuration
                ), let preparedImage = Self.preparedImage(
                    from: image,
                    logicalSize: NSSize(
                        width: window.frame.width,
                        height: window.frame.height
                    )
                ) {
                    images[window.windowID] = preparedImage
                }
            }
            return images
        } catch {
            return [:]
        }
    }

    static func preparedImage(
        from image: CGImage,
        logicalSize: NSSize
    ) -> NSImage? {
        guard let analysis = visualAnalysis(of: image) else { return nil }
        let minimumVisiblePixels = max(
            8,
            (image.width * image.height) / 500
        )
        guard analysis.visiblePixelCount >= minimumVisiblePixels else {
            return nil
        }

        let padding = max(
            1,
            Int(ceil(max(
                analysis.visibleBounds.width,
                analysis.visibleBounds.height
            ) * 0.08))
        )
        let imageBounds = CGRect(
            x: 0,
            y: 0,
            width: image.width,
            height: image.height
        )
        let cropBounds = analysis.visibleBounds
            .insetBy(dx: -CGFloat(padding), dy: -CGFloat(padding))
            .intersection(imageBounds)
            .integral
        guard !cropBounds.isEmpty,
              let croppedImage = image.cropping(to: cropBounds) else {
            return nil
        }

        let horizontalScale = logicalSize.width > 0
            ? CGFloat(image.width) / logicalSize.width
            : 1
        let verticalScale = logicalSize.height > 0
            ? CGFloat(image.height) / logicalSize.height
            : 1
        let croppedLogicalSize = NSSize(
            width: CGFloat(croppedImage.width) / max(horizontalScale, 1),
            height: CGFloat(croppedImage.height) / max(verticalScale, 1)
        )
        let result = NSImage(
            cgImage: croppedImage,
            size: croppedLogicalSize
        )
        result.isTemplate = analysis.coloredPixelFraction < 0.02
        return result
    }

    private struct VisualAnalysis {
        let visiblePixelCount: Int
        let coloredPixelFraction: Double
        let visibleBounds: CGRect
    }

    private static func visualAnalysis(
        of image: CGImage
    ) -> VisualAnalysis? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        let byteCount = bytesPerRow * height
        let buffer = UnsafeMutableRawPointer.allocate(
            byteCount: byteCount,
            alignment: 64
        )
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)
        defer { buffer.deallocate() }

        guard let context = CGContext(
            data: buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return nil
        }
        context.setBlendMode(.copy)
        context.draw(
            image,
            in: CGRect(x: 0, y: 0, width: width, height: height)
        )

        let pixels = buffer.bindMemory(to: UInt8.self, capacity: byteCount)
        var visiblePixelCount = 0
        var coloredPixelCount = 0
        var minimumX = width
        var minimumY = height
        var maximumX = -1
        var maximumY = -1

        for pixelIndex in 0..<(width * height) {
            let offset = pixelIndex * bytesPerPixel
            let alpha = Double(pixels[offset + 3]) / 255
            guard alpha > 0.03 else { continue }

            visiblePixelCount += 1
            let x = pixelIndex % width
            let y = pixelIndex / width
            minimumX = min(minimumX, x)
            minimumY = min(minimumY, y)
            maximumX = max(maximumX, x)
            maximumY = max(maximumY, y)

            let red = min(1, (Double(pixels[offset]) / 255) / alpha)
            let green = min(1, (Double(pixels[offset + 1]) / 255) / alpha)
            let blue = min(1, (Double(pixels[offset + 2]) / 255) / alpha)
            if max(red, green, blue) - min(red, green, blue) > 0.08 {
                coloredPixelCount += 1
            }
        }

        guard visiblePixelCount > 0 else {
            return VisualAnalysis(
                visiblePixelCount: 0,
                coloredPixelFraction: 0,
                visibleBounds: .zero
            )
        }
        let coloredPixelFraction = visiblePixelCount == 0
            ? 0
            : Double(coloredPixelCount) / Double(visiblePixelCount)
        return VisualAnalysis(
            visiblePixelCount: visiblePixelCount,
            coloredPixelFraction: coloredPixelFraction,
            visibleBounds: CGRect(
                x: minimumX,
                y: minimumY,
                width: maximumX - minimumX + 1,
                height: maximumY - minimumY + 1
            )
        )
    }
}
