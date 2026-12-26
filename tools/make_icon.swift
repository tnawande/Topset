// Draws the app icon: three plates on a bar, each bigger than the last, with the top one in plate yellow.
// Run: swift tools/make_icon.swift Topset/Assets.xcassets/AppIcon.appiconset
import AppKit

let side = 1024
let folder = URL(fileURLWithPath: CommandLine.arguments[1])

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

/// iOS draws its own background behind the dark and tinted icons, so those two have none.
func draw(_ name: String, background: CGColor?, bar: CGColor, plates: CGColor, top: CGColor) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let alpha: CGImageAlphaInfo = background == nil ? .premultipliedLast : .noneSkipLast
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue)!
    if let background {
        context.setFillColor(background)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    }
    func block(x: CGFloat, width: CGFloat, height: CGFloat, radius: CGFloat, _ fill: CGColor) {
        let box = CGRect(x: x, y: (CGFloat(side) - height) / 2, width: width, height: height)
        context.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(fill)
        context.fillPath()
    }
    block(x: 96, width: 832, height: 70, radius: 35, bar)
    for (index, height) in [340, 512, 700].enumerated() {
        block(x: 200 + CGFloat(index) * 218, width: 180, height: CGFloat(height), radius: 44, index == 2 ? top : plates)
    }
    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try image.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}

try draw("icon.png", background: color(0x0C0C0D), bar: color(0x55554F), plates: color(0xF4F2EC), top: color(0xF4C430))
try draw("icon-dark.png", background: nil, bar: color(0x55554F), plates: color(0xF4F2EC), top: color(0xF4C430))
try draw("icon-tinted.png", background: nil, bar: color(0x4A4A4A), plates: color(0x8E8E8E), top: color(0xFFFFFF))
