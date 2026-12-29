import UIKit

extension CropGeometry {
    /// Maps AVFoundation's normalized, top-left sensor coordinates to pixels
    /// in the upright image. Pass the original photo orientation before normalization.
    public static func uprightPixelRect(
        sensorRect: CGRect,
        orientation: UIImage.Orientation,
        imageSize: CGSize
    ) -> CGRect? {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              sensorRect.origin.x.isFinite, sensorRect.origin.y.isFinite,
              sensorRect.width.isFinite, sensorRect.height.isFinite,
              sensorRect.width > 0, sensorRect.height > 0 else { return nil }

        let rect = sensorRect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !rect.isNull, !rect.isEmpty else { return nil }

        // Transform all four edges before rounding so fractional pixels at
        // the boundary are retained, including for mirrored camera images.
        let x = rect.minX, y = rect.minY
        let right = 1 - rect.maxX, bottom = 1 - rect.maxY
        let w = rect.width, h = rect.height
        let upright: CGRect
        switch orientation {
        case .up: upright = rect
        case .down: upright = CGRect(x: right, y: bottom, width: w, height: h)
        case .left: upright = CGRect(x: y, y: right, width: h, height: w)
        case .right: upright = CGRect(x: bottom, y: x, width: h, height: w)
        case .upMirrored: upright = CGRect(x: right, y: y, width: w, height: h)
        case .downMirrored: upright = CGRect(x: x, y: bottom, width: w, height: h)
        case .leftMirrored: upright = CGRect(x: y, y: x, width: h, height: w)
        case .rightMirrored: upright = CGRect(x: bottom, y: right, width: h, height: w)
        @unknown default: return nil
        }
        let pixels = upright.applying(CGAffineTransform(scaleX: imageSize.width, y: imageSize.height))
            .integral.intersection(CGRect(origin: .zero, size: imageSize))
        return pixels.isNull || pixels.isEmpty ? nil : pixels
    }
}
