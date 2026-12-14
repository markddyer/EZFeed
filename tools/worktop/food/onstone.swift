// Lays a food cut-out on a piece of the app's stone with the app's shadows, to judge it by eye.
// Use: swift onstone.swift <stone.png> <cutout.png> <out.png> <dark|light>
import AppKit
let a = CommandLine.arguments
guard a.count >= 5, let stoneImage = NSImage(contentsOfFile: a[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let food = NSImage(contentsOfFile: a[2])?.cgImage(forProposedRect: nil, context: nil, hints: nil)
else { print("ONSTONE_BAD_INPUT"); exit(1) }
let dark = a[4] == "dark"
let pad = 90
let w = food.width + pad * 2, h = food.height + pad * 2
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// The stone fills the canvas.
let s = max(CGFloat(w) / CGFloat(stoneImage.width), CGFloat(h) / CGFloat(stoneImage.height))
ctx.draw(stoneImage, in: CGRect(x: 0, y: 0, width: CGFloat(stoneImage.width) * s, height: CGFloat(stoneImage.height) * s))
let pt = CGFloat(food.width) / 385           // source pixels for one point on the phone
let rect = CGRect(x: pad, y: pad, width: food.width, height: food.height)
func layer(_ alpha: CGFloat, _ blur: CGFloat, _ x: CGFloat, _ y: CGFloat) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: x * pt, height: -y * pt), blur: blur * 2 * pt, color: CGColor(gray: 0, alpha: alpha))
    ctx.draw(food, in: rect)
    ctx.restoreGState()
}
layer(dark ? 0.62 : 0.26, dark ? 13 : 11, 10, 11)
layer(dark ? 0.80 : 0.34, dark ? 2 : 1.5, 1.5, 2)
let out = ctx.makeImage()!
try! NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3]))
print("onstone: \(w)x\(h)")
