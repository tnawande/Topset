// Draws the app icon: a plate seen end-on. Run: swift tools/make_icon.swift <output.png>
import AppKit
let s = 1024
let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let ink = CGColor(srgbRed: 0.055, green: 0.055, blue: 0.06, alpha: 1)
let yellow = CGColor(srgbRed: 0.957, green: 0.769, blue: 0.188, alpha: 1)
func disc(_ r: CGFloat, _ c: CGColor) {
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: 512 - r, y: 512 - r, width: 2 * r, height: 2 * r))
}
ctx.setFillColor(ink); ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
disc(400, yellow); disc(338, ink); disc(318, yellow); disc(150, ink); disc(122, yellow); disc(62, ink)
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
