// Adds one soft light from the top left to a cut-out: each piece gets brighter on its top left side and darker on
// its bottom right side, from the shape of its own alpha. The pieces do not move.
// Use: swift relight.swift <in.png> <out.png> [lit gain, default 0.14] [shade gain, default 0.30] [blur, default width/55]
import AppKit

let args = CommandLine.arguments
guard args.count >= 3, let source = NSImage(contentsOfFile: args[1]),
      let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil)
else { print("RELIGHT_BAD_INPUT"); exit(1) }
let lit = args.count > 3 ? Double(args[3]) ?? 0.14 : 0.14
let shade = args.count > 4 ? Double(args[4]) ?? 0.30 : 0.30

let w = cg.width, h = cg.height
let radius = args.count > 5 ? Int(args[5]) ?? max(w / 55, 4) : max(w / 55, 4)
var px = [UInt8](repeating: 0, count: w * h * 4)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue
px.withUnsafeMutableBytes { raw in
    let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: space, bitmapInfo: info)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
}

// The alpha as a height: 1 inside a piece, 0 outside. Three box blurs make a soft dome over each piece.
var height = [Float](repeating: 0, count: w * h)
for p in 0..<(w * h) { height[p] = Float(px[p * 4 + 3]) / 255 }

func boxBlur(_ a: inout [Float], _ r: Int) {
    var b = [Float](repeating: 0, count: w * h)
    let n = Float(2 * r + 1)
    for y in 0..<h {
        var sum: Float = 0
        for x in -r...r { sum += a[y * w + min(max(x, 0), w - 1)] }
        for x in 0..<w {
            b[y * w + x] = sum / n
            sum += a[y * w + min(x + r + 1, w - 1)] - a[y * w + max(x - r, 0)]
        }
    }
    for x in 0..<w {
        var sum: Float = 0
        for y in -r...r { sum += b[min(max(y, 0), h - 1) * w + x] }
        for y in 0..<h {
            a[y * w + x] = sum / n
            sum += b[min(y + r + 1, h - 1) * w + x] - b[max(y - r, 0) * w + x]
        }
    }
}
for _ in 0..<3 { boxBlur(&height, radius) }

// The slope toward the bottom right: it rises on a piece's top left side (toward the window) and falls on its bottom
// right side. One pixel of slope is small, so it is scaled by the blur's width.
let scale = Float(radius) * 2.2
var changed = 0
for y in 1..<(h - 1) {
    for x in 1..<(w - 1) {
        let p = y * w + x
        let alpha = Int(px[p * 4 + 3])
        guard alpha > 0 else { continue }
        let gx = height[p + 1] - height[p - 1], gy = height[p + w] - height[p - w]
        let slope = max(-1, min(1, (gx + gy) * scale))
        let factor = 1 + Double(slope) * (slope > 0 ? lit : shade)
        for c in 0..<3 {
            px[p * 4 + c] = UInt8(max(0, min(Double(alpha), Double(px[p * 4 + c]) * factor)))
        }
        changed += 1
    }
}

let outImage = px.withUnsafeMutableBytes { raw -> CGImage in
    let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: space, bitmapInfo: info)!
    return ctx.makeImage()!
}
let rep = NSBitmapImageRep(cgImage: outImage)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("relight: \(w)x\(h), blur \(radius), lit \(lit), shade \(shade), \(changed) pixels")
