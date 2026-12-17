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
        let edges = CIFilter.edges()
        edges.inputImage = ci
        edges.intensity = 6
        guard let edgeImage = edges.outputImage else { return nil }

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
}
