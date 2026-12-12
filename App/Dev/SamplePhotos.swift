#if EZFEED_DEV
import UIKit

/// Made-up photos for the sample data (EZFeedDev only; the repository is public, so no real photo): a bowl on a table,
/// drawn in code, its colours picked from the name.
enum SamplePhotos {
    static func dish(_ name: String) -> Data? {
        let seed = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let foods: [UIColor] = [UIColor(red: 0.85, green: 0.38, blue: 0.18, alpha: 1),
                                UIColor(red: 0.93, green: 0.70, blue: 0.25, alpha: 1),
                                UIColor(red: 0.45, green: 0.62, blue: 0.25, alpha: 1)]
        let food = foods[seed % foods.count]
        let size = CGSize(width: 900, height: 600)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let table = CGGradient(colorsSpace: nil, colors: [UIColor(red: 0.62, green: 0.45, blue: 0.32, alpha: 1).cgColor,
                                                              UIColor(red: 0.42, green: 0.29, blue: 0.20, alpha: 1).cgColor] as CFArray,
                                   locations: nil)!
            context.cgContext.drawLinearGradient(table, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor(white: 0.97, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 210, y: 110, width: 480, height: 380)).fill()
            food.setFill()
            UIBezierPath(ovalIn: CGRect(x: 260, y: 150, width: 380, height: 300)).fill()
            UIColor(red: 0.30, green: 0.55, blue: 0.25, alpha: 1).setFill()
            for (x, y) in [(400, 250), (470, 300), (430, 340), (510, 240)] {
                UIBezierPath(ovalIn: CGRect(x: x, y: y, width: 26, height: 18)).fill()
            }
        }
        return image.jpegData(compressionQuality: 0.8)
    }
}
#endif
