import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO

enum ImageTools {
    /// Redraws the image upright (bakes in EXIF orientation) and caps its size.
    static func normalized(_ image: UIImage, maxDimension: CGFloat = 1600) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        let ratio = min(1, maxDimension / longest)
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Yellow outlines on a transparent background. Easier to match structure (windows,
    /// door openings, ceiling lines) than a faded ghost photo, especially after a renovation.
    static func edgeOverlay(_ image: UIImage) -> UIImage? {
        guard let ci = CIImage(image: image) else { return nil }
        // Blur first so fine texture does not turn into lines.
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = ci.clampedToExtent()
        blur.radius = 1.5
        let edges = CIFilter.edges()
        edges.inputImage = blur.outputImage
        edges.intensity = 6
        let thicken = CIFilter.morphologyMaximum()
        thicken.inputImage = edges.outputImage
        thicken.radius = 1.5

        // Drop weak edges and push the rest to full strength.
        let gain = CIFilter.colorMatrix()
        gain.inputImage = thicken.outputImage
        gain.rVector = CIVector(x: 12, y: 12, z: 12, w: 0)
        gain.gVector = CIVector(x: 12, y: 12, z: 12, w: 0)
        gain.bVector = CIVector(x: 12, y: 12, z: 12, w: 0)
        gain.biasVector = CIVector(x: -0.3, y: -0.3, z: -0.3, w: 0)
        let clamp = CIFilter.colorClamp()
        clamp.inputImage = gain.outputImage
        guard let edgeImage = clamp.outputImage else { return nil }

        // Use the edge brightness as alpha and paint the lines yellow.
        let matrix = CIFilter.colorMatrix()
        matrix.inputImage = edgeImage
        matrix.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        matrix.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        matrix.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        matrix.aVector = CIVector(x: 1, y: 0, z: 0, w: 0)
        matrix.biasVector = CIVector(x: 1.0, y: 0.85, z: 0.1, w: 0)
        guard let out = matrix.outputImage,
              let cg = CIContext().createCGImage(out, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// 35mm-equivalent focal length from the photo's EXIF, if present.
    static func focalLength35(from data: Data) -> Double? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let value = exif[kCGImagePropertyExifFocalLenIn35mmFilm] as? NSNumber else { return nil }
        let v = value.doubleValue
        return v > 0 ? v : nil
    }

    /// Roll and pitch of the phone when it took the photo, on the same scale as LevelMonitor.
    /// iPhones store the accelerometer vector in the Apple maker note under key 8.
    static func tilt(from data: Data) -> Tilt? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let maker = props[kCGImagePropertyMakerAppleDictionary] as? [String: Any],
              let v = (maker["8"] as? [NSNumber])?.map(\.doubleValue), v.count == 3 else { return nil }
        let length = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).squareRoot()
        guard length > 0.5 else { return nil }

        // Turn the vector so that the bottom of the picture is -y, however the phone was held.
        var (x, y): (Double, Double)
        switch (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1 {
        case 6: (x, y) = (v[0], v[1])
        case 8: (x, y) = (-v[0], -v[1])
        case 3: (x, y) = (v[1], -v[0])
        case 1: (x, y) = (-v[1], v[0])
        default: return nil
        }
        var z = v[2]
        // Pointed almost straight up or down, the picture has no reliable bottom.
        guard abs(y) / length > 0.2 else { return nil }
        // The stored axes run opposite to CoreMotion's. Gravity points at the bottom of the picture.
        if y > 0 { (x, y, z) = (-x, -y, -z) }
        return Tilt(roll: atan2(x, -y) * 180 / .pi, pitch: asin(max(-1, min(1, z / length))) * 180 / .pi)
    }
}
