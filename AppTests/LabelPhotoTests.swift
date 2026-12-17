import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit
@testable import EZFeedDev

/// DR-34 (owner, 11 December 2026: "sharper photos"): a label photo keeps only the part with printed words, and is
/// never bigger than the AI package sends as it is.
@MainActor
struct LabelPhotoTests {
    let photo = CGSize(width: 4_000, height: 3_000)

    func lines(_ count: Int, at origin: CGPoint) -> [CGRect] {
        (0..<count).map { CGRect(x: origin.x, y: origin.y + CGFloat($0) * 60, width: 700, height: 40) }
    }

    @Test func dr34_aSmallTableKeepsOnlyItsLines() throws {
        let table = lines(9, at: CGPoint(x: 2_400, y: 1_600))
        let kept = try #require(LabelPhoto.keep(lines: table, in: photo))
        for line in table { #expect(kept.contains(line)) }
        #expect(kept.width * kept.height < photo.width * photo.height / 4)
    }

    @Test func dr34_aFewBigWordsKeepTheWholePhoto() {
        #expect(LabelPhoto.keep(lines: lines(3, at: CGPoint(x: 100, y: 100)), in: photo) == nil)
    }

    @Test func dr34_wordsAllOverKeepTheWholePhoto() {
        let spread = lines(4, at: CGPoint(x: 50, y: 50)) + lines(4, at: CGPoint(x: 3_200, y: 2_700))
        #expect(LabelPhoto.keep(lines: spread, in: photo) == nil)
    }

    @Test func dr34_theKeptPartStaysInsideThePhoto() throws {
        let kept = try #require(LabelPhoto.keep(lines: lines(8, at: CGPoint(x: 3_250, y: 2_400)), in: photo))
        #expect(CGRect(origin: .zero, size: photo).contains(kept))
    }

    /// The whole path, with Apple's Vision: a printed table in one corner of a big photo comes back cut round it, and
    /// no photo is bigger than the package's limits (about 1.15 million pixels, 1,568 on the long edge).
    @Test func dr34_aPhotoIsCutRoundItsTableAndFitsThePackage() async throws {
        let table = Self.picture(size: photo) { context in
            let font = UIFont.systemFont(ofSize: 44, weight: .medium)
            let rows = ["Typical values per 100g", "Energy 2050kJ / 490kcal", "Fat 24g", "of which saturates 12g",
                        "Carbohydrate 62g", "of which sugars 33g", "Fibre 2.1g", "Protein 5.8g", "Salt 0.6g"]
            for (row, text) in rows.enumerated() {
                (text as NSString).draw(at: CGPoint(x: 2_600, y: 1_900 + CGFloat(row) * 64),
                                        withAttributes: [.font: font, .foregroundColor: UIColor.black])
            }
            _ = context
        }
        let cut = try #require(await LabelPhoto.jpeg(table).flatMap(Self.size))
        #expect(cut.width * cut.height <= LabelPhoto.maxPixels)
        #expect(abs(cut.width / cut.height - 4.0 / 3.0) > 0.05)  // not the whole 4:3 photo

        let blank = Self.picture(size: photo) { _ in }
        let whole = try #require(await LabelPhoto.jpeg(blank).flatMap(Self.size))
        #expect(whole.width * whole.height <= LabelPhoto.maxPixels)
        #expect(max(whole.width, whole.height) <= 1_568)
        #expect(abs(whole.width / whole.height - 4.0 / 3.0) < 0.01)
    }

    static func picture(size: CGSize, draw: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(context)
        }
    }

    static func size(_ jpeg: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return CGSize(width: image.width, height: image.height)
    }
}
