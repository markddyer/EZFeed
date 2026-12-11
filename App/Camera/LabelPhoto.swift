import UIKit
import Vision

/// DR-34 (owner, 11 December 2026: "sharper photos"): a label photo keeps only the part with printed words.
///
/// The AI package sends at most about 1.15 million pixels a photo (`ClaudeImage.maxPixelCount` in
/// ClaudeForFoundationModels 0.2.3), so small print is lost when the table fills only part of the photo. Apple's
/// Vision finds the lines of words on the phone (free, nothing leaves the phone), and the rest of the photo is cut
/// away before it is made smaller. Few lines found, or words all over: the whole photo is kept, as before.
enum LabelPhoto {
    /// Just under the package's own limits, so it sends these pixels as they are.
    static let maxPixels: CGFloat = 1_140_000
    static let maxLongEdge: CGFloat = 1_560
    /// The photo is drawn upright at up to this size before the words are found (a 12 MP photo is 4,032 wide).
    static let workingLongEdge: CGFloat = 4_032
    /// A nutrition table has at least 8 lines; a pack front has a few big words only.
    static let minimumLines = 6
    /// The part kept must be clearly smaller than the photo, or cutting gains nothing.
    static let largestShare: CGFloat = 0.8

    static func jpeg(_ image: UIImage) async -> Data? {
        guard let upright = upright(image) else { return nil }
        let size = CGSize(width: upright.width, height: upright.height)
        let lines = await lineBoxes(in: upright, size: size)
        let kept = keep(lines: lines, in: size).flatMap { upright.cropping(to: $0) } ?? upright
        return resized(kept)
    }

    /// The part to keep: every line of words with a margin round it, or nil to keep the whole photo.
    static func keep(lines: [CGRect], in size: CGSize) -> CGRect? {
        guard lines.count >= minimumLines, let first = lines.first else { return nil }
        let words = lines.dropFirst().reduce(first) { $0.union($1) }
        let margin = max(size.width, size.height) * 0.05
        let kept = words.insetBy(dx: -margin, dy: -margin).integral.intersection(CGRect(origin: .zero, size: size))
        guard !kept.isNull, kept.width * kept.height < size.width * size.height * largestShare else { return nil }
        return kept
    }

    /// Every line Vision finds, in pixels from the top left. All lines count, sure or not: more lines keep more.
    private static func lineBoxes(in image: CGImage, size: CGSize) async -> [CGRect] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        guard let lines = try? await request.perform(on: image, orientation: .up) else { return [] }
        return lines.map { $0.boundingBox.toImageCoordinates(size, origin: .upperLeft) }
    }

    private static func upright(_ image: UIImage) -> CGImage? {
        let size = image.size
        let scale = min(1, workingLongEdge / max(size.width, size.height, 1))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }.cgImage
    }

    private static func resized(_ image: CGImage) -> Data? {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let scale = min(1, maxLongEdge / max(width, height, 1), (maxPixels / max(width * height, 1)).squareRoot())
        let target = CGSize(width: max(1, (width * scale).rounded(.down)),
                            height: max(1, (height * scale).rounded(.down)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
