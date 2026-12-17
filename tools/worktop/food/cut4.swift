// Use: swift cut4.swift <in.png> <out prefix> <first number>
// Cuts a picture into four parts: <prefix><n>.png ... <prefix><n+3>.png. The cuts go along the fully clear row and
// column nearest the middle, so no bit is cut in two.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 4, let first = Int(args[3]),
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { print("cut4: bad input"); exit(1) }
let w = image.width, h = image.height
var pixels = [UInt8](repeating: 0, count: w * h * 4)
let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
func rowClear(_ y: Int) -> Bool { (0..<w).allSatisfy { pixels[(y * w + $0) * 4 + 3] == 0 } }
func columnClear(_ x: Int) -> Bool { (0..<h).allSatisfy { pixels[($0 * w + x) * 4 + 3] == 0 } }
func nearest(_ middle: Int, _ limit: Int, _ clear: (Int) -> Bool) -> Int? {
    for step in 0..<(limit / 4) {
        if clear(middle + step) { return middle + step }
        if clear(middle - step) { return middle - step }
    }
    return nil
}
guard let cutY = nearest(h / 2, h, rowClear), let cutX = nearest(w / 2, w, columnClear) else { print("cut4: no clear cut"); exit(1) }
print("cut4: \(w)x\(h), cut at x \(cutX), y \(cutY)")
var n = first
for rect in [CGRect(x: 0, y: 0, width: cutX, height: cutY), CGRect(x: cutX, y: 0, width: w - cutX, height: cutY),
             CGRect(x: 0, y: cutY, width: cutX, height: h - cutY), CGRect(x: cutX, y: cutY, width: w - cutX, height: h - cutY)] {
    guard let part = image.cropping(to: rect) else { print("cut4: no crop"); exit(1) }
    let url = URL(fileURLWithPath: "\(args[2])\(n).png")
    guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
    CGImageDestinationAddImage(out, part, nil)
    CGImageDestinationFinalize(out)
    print("cut4: \(url.lastPathComponent) \(Int(rect.width))x\(Int(rect.height))")
    n += 1
}
