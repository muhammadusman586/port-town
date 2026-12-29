import AppKit
import ImageIO
import PortTownUI
import SwiftUI

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func sheet(_ width: Int, _ height: Int) -> CGContext {
    let canvas = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    canvas.interpolationQuality = .high
    return canvas
}

func edges(of photo: CGImage) -> CGRect {
    let canvas = sheet(photo.width, photo.height)
    canvas.draw(photo, in: CGRect(x: 0, y: 0, width: photo.width, height: photo.height))
    let bytes = canvas.data!.assumingMemoryBound(to: UInt8.self)
    var box = CGRect.null
    for y in stride(from: 0, to: photo.height, by: 2) {
        for x in stride(from: 0, to: photo.width, by: 2) where bytes[y * canvas.bytesPerRow + x * 4 + 3] > 250 {
            box = box.union(CGRect(x: x, y: photo.height - 1 - y, width: 1, height: 1))
        }
    }
    return box
}

func icon(_ house: CGImage, _ box: CGRect, tall: CGFloat) -> CGImage {
    let canvas = sheet(1024, 1024)
    let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        .path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath
    let amber = [
        CGColor(srgbRed: 1, green: 0.81, blue: 0.4, alpha: 1),
        CGColor(srgbRed: 0.95, green: 0.67, blue: 0.1, alpha: 1),
    ]
    canvas.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: CGColor(gray: 0, alpha: 0.28))
    canvas.addPath(tile)
    canvas.setFillColor(amber[1])
    canvas.fillPath()
    canvas.setShadow(offset: .zero, blur: 0, color: nil)
    canvas.addPath(tile)
    canvas.clip()
    let blend = CGGradient(colorsSpace: space, colors: amber as CFArray, locations: nil)!
    canvas.drawLinearGradient(blend, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    let scale = tall / box.height
    canvas.translateBy(x: 512 - box.midX * scale, y: 512 - box.midY * scale)
    canvas.scaleBy(x: scale, y: scale)
    canvas.draw(house, in: CGRect(x: 0, y: 0, width: house.width, height: house.height))
    return canvas.makeImage()!
}

func shrink(_ image: CGImage, to size: Int) -> CGImage {
    var image = image
    while image.width > size {
        let half = image.width / 2
        let canvas = sheet(half, half)
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: half, height: half))
        image = canvas.makeImage()!
    }
    return image
}

func save(_ image: CGImage, _ file: URL) {
    let output = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { fatalError("Could not save \(file.path)") }
}

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "PortTown.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let photo = await ToyStudio(scale: 12).moment(of: ToyHouse("map-club", 8000), pose: .running, isDark: false)!
let box = edges(of: photo)
let large = icon(photo, box, tall: 600)
let small = icon(photo, box, tall: 700)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        save(shrink(points < 128 ? small : large, to: points * scale), folder.appending(path: name))
    }
}
