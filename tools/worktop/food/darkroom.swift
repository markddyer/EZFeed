// Makes the dark-room version of a food cut-out: one window at the top left, almost no light from other sides.
// Each piece keeps its colour on its top left side and falls to deep shadow on its bottom right side, from the shape
// of its own alpha. Pale parts lose their glare. The pieces do not move and the alpha does not change.
// Use: swift darkroom.swift <in.png> <out.png> [lit 0.95] [floor 0.16] [blur width/55] [pale 0.22] [all 1.0] [flat]
//   lit: how bright the window side stays; floor: how dark the far side gets; pale: how much glare pale parts lose;
//   all: one more gain on everything (1 = none); flat: no window side (the small bits: the app turns each one, so a
//   shaded side would point anywhere): every bit gets `all`, a little darker at its edge, and pale bits lose glare.
import AppKit

let args = CommandLine.arguments
guard args.count >= 3, let source = NSImage(contentsOfFile: args[1]),
      let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil)
else { print("DARKROOM_BAD_INPUT"); exit(1) }
func number(_ i: Int, _ d: Double) -> Double { args.count > i ? Double(args[i]) ?? d : d }
let lit = number(3, 0.95), floorGain = number(4, 0.16)
let w = cg.width, h = cg.height
let radius = args.count > 5 ? Int(args[5]) ?? max(w / 55, 3) : max(w / 55, 3)
let pale = number(6, 0.22), all = number(7, 1.0)
let flat = args.count > 8 && args[8] == "flat"

var px = [UInt8](repeating: 0, count: w * h * 4)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue
px.withUnsafeMutableBytes { raw in
    let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: space, bitmapInfo: info)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
}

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

// The alpha as a height: a broad dome for the turn from light to shadow, and a tight one for the dark far edge.
var broad = [Float](repeating: 0, count: w * h)
for p in 0..<(w * h) { broad[p] = Float(px[p * 4 + 3]) / 255 }
var tight = broad
for _ in 0..<3 { boxBlur(&broad, radius) }
let small = max(radius / 4, 1)
for _ in 0..<3 { boxBlur(&tight, small) }

func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = max(0, min(1, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)
}

var changed = 0
for y in 1..<(h - 1) {
    for x in 1..<(w - 1) {
        let p = y * w + x
        let alpha = Double(px[p * 4 + 3])
        guard alpha > 0 else { continue }
        // Slope toward the bottom right: above zero on the window side, below zero on the far side.
        let slopeBroad = Double((broad[p + 1] - broad[p - 1]) + (broad[p + w] - broad[p - w])) * Double(radius) * 2.2
        let slopeTight = Double((tight[p + 1] - tight[p - 1]) + (tight[p + w] - tight[p - w])) * Double(small) * 2.2
        // 1 on the window side, 0 on the far side.
        let turn = smooth(-0.55, 0.25, slopeBroad)
        var gain = floorGain + (lit - floorGain) * turn
        if flat {
            // No window side: only the edge, all round, is a little darker.
            gain = 0.82 + 0.18 * Double(tight[p])
        } else {
            // The far edge itself goes darker still: there the piece turns away from the window.
            gain *= 1 - 0.55 * smooth(0.05, 0.6, -slopeTight)
        }
        // Pale parts (salt, cut faces) lose their glare.
        let r = Double(px[p * 4]) / alpha, g = Double(px[p * 4 + 1]) / alpha, b = Double(px[p * 4 + 2]) / alpha
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        gain *= 1 - pale * smooth(0.55, 0.95, luma)
        gain *= all
        for c in 0..<3 {
            px[p * 4 + c] = UInt8(max(0, min(alpha, Double(px[p * 4 + c]) * gain)))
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
print("darkroom: \(w)x\(h), blur \(radius)/\(small), lit \(lit), floor \(floorGain), pale \(pale), all \(all), \(changed) pixels")
