// Makes an app picture from a scatter cut-out: drops tiny specks and faint haze, trims the empty edge, keeps the
// shape, scales to a width.
// Use: swift prep-lay.swift <in.png> <out.png> <width in pixels, or x0.75 for a scale> [least speck area, default 40] [full]
// DR-42: every food picture has ONE scale (x0.75 of Codex's picture, shown at 3x), so a lemon is as big as a tomato.
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let source = NSImage(contentsOfFile: args[1]),
      let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil),
      args[3].hasPrefix("x") ? Double(args[3].dropFirst()) != nil : Int(args[3]) != nil
else { print("PREP_BAD_INPUT"); exit(1) }
let least = args.count > 4 ? Int(args[4]) ?? 40 : 40

let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue
px.withUnsafeMutableBytes { raw in
    let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: space, bitmapInfo: info)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
}

// LO in the environment: the alpha under which a pixel goes clear (default 24; more for a picture with haze).
let lo = Int(ProcessInfo.processInfo.environment["LO"] ?? "") ?? 24
// Levels on the alpha: faint haze (under 24) goes clear, nearly solid (over 228) goes solid; edges stay soft.
for p in 0..<(w * h) {
    let a = Int(px[p * 4 + 3])
    guard a > 0 else { continue }
    let b = min(max((a - lo) * 255 / (228 - lo), 0), 255)
    if b == 0 { px[p * 4] = 0; px[p * 4 + 1] = 0; px[p * 4 + 2] = 0; px[p * 4 + 3] = 0; continue }
    for c in 0..<3 { px[p * 4 + c] = UInt8(min(Int(px[p * 4 + c]) * b / a, b)) }
    px[p * 4 + 3] = UInt8(b)
}

var solid = 0, clear = 0, part = 0
for p in 0..<(w * h) {
    switch px[p * 4 + 3] {
    case 0: clear += 1
    case 255: solid += 1
    default: part += 1
    }
}

var label = [Int32](repeating: 0, count: w * h)
var sizes: [Int] = [0]
var stack: [Int] = []
for start in 0..<(w * h) where label[start] == 0 && px[start * 4 + 3] > 24 {
    let id = Int32(sizes.count)
    var count = 0
    stack.append(start); label[start] = id
    while let p = stack.popLast() {
        count += 1
        let x = p % w, y = p / w
        for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && ny >= 0 && nx < w && ny < h {
            let q = ny * w + nx
            if label[q] == 0 && px[q * 4 + 3] > 24 { label[q] = id; stack.append(q) }
        }
    }
    sizes.append(count)
}
var minX = w, minY = h, maxX = 0, maxY = 0, dropped = 0, kept = 0
for p in 0..<(w * h) {
    let id = Int(label[p])
    if id == 0 || sizes[id] < least {
        if px[p * 4 + 3] != 0 { dropped += 1 }
        px[p * 4] = 0; px[p * 4 + 1] = 0; px[p * 4 + 2] = 0; px[p * 4 + 3] = 0
    } else {
        let x = p % w, y = p / w
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    }
}
kept = sizes.dropFirst().filter { $0 >= least }.count
guard maxX > minX, maxY > minY else { print("PREP_EMPTY"); exit(1) }

let cleaned: CGImage = px.withUnsafeMutableBytes { raw in
    CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
              space: space, bitmapInfo: info)!.makeImage()!
}
let pad = 6
// "full" as the 5th word keeps the whole frame (a picture that repeats needs its own edges).
let full = args.count > 5 && args[5] == "full"
let boxX = full ? 0 : max(minX - pad, 0), boxY = full ? 0 : max(minY - pad, 0)
let boxW = full ? w : min(maxX + pad, w - 1) - boxX + 1, boxH = full ? h : min(maxY + pad, h - 1) - boxY + 1
let scale = args[3].hasPrefix("x") ? Double(args[3].dropFirst())! : Double(Int(args[3])!) / Double(boxW)
let outW = Int((Double(boxW) * scale).rounded())
let outH = Int((Double(boxH) * scale).rounded())
let out = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: outW * 4,
                    space: space, bitmapInfo: info)!
out.interpolationQuality = .high
// CGContext's y runs up; the pixel rows run down.
let drawX = -Double(boxX) * scale
let drawY = -(Double(h) - Double(boxY) - Double(boxH)) * scale
out.draw(cleaned, in: CGRect(x: drawX, y: drawY, width: Double(w) * scale, height: Double(h) * scale))
let rep = NSBitmapImageRep(cgImage: out.makeImage()!)
guard let data = rep.representation(using: .png, properties: [:]) else { print("PREP_NO_PNG"); exit(1) }
try data.write(to: URL(fileURLWithPath: args[2]))
let touchesEdge = minX <= 1 || minY <= 1 || maxX >= w - 2 || maxY >= h - 2
print("prep: \(w)x\(h) clear \(clear * 100 / (w * h))% solid \(solid * 100 / (w * h))% part \(part * 100 / (w * h))% -> \(outW)x\(outH); pieces kept \(kept) of \(sizes.count - 1); specks dropped \(dropped) px; touches edge: \(touchesEdge); \(data.count / 1024) KB")
