import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// stone.swift <in.png> <out-light.jpg> <out-dark.jpg>
let args = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let w = image.width, h = image.height
var grey = [UInt8](repeating: 0, count: w * h)
let space = CGColorSpace(name: CGColorSpace.linearGray)!
let out = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
let ctx = CGContext(data: &grey, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: out,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)!
ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
let values = grey.map { Double($0) / 255 }
let mean = values.reduce(0, +) / Double(values.count)
let sd = (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
print("mean \(mean) sd \(sd)")

func write(_ path: String, centre: Double, spread: Double, low: Double, high: Double) {
    let k = spread / sd
    var bytes = values.map { UInt8(max(low, min(high, centre + ($0 - mean) * k)) * 255) }
    let c = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: out,
                      bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    let made = c.makeImage()!
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, made, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
    CGImageDestinationFinalize(dest)
}
// Light page: multiplied over the page colour, so white changes nothing.
write(args[2], centre: 0.885, spread: 0.050, low: 0.62, high: 1.0)
// Dark page: screened over the page colour, so black changes nothing.
write(args[3], centre: 0.060, spread: 0.034, low: 0.0, high: 0.30)
_ = space
