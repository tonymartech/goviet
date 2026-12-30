// Sinh icon nguồn nhập cho bộ gõ hệ thống: cat Sources/Badge.swift tools/icon.swift > /tmp/icon.swift && swift /tmp/icon.swift IM/menu.tiff
import Cocoa
let img = Badge.image("V", filled: true)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = img.size  // 2x cho màn Retina
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
img.draw(in: NSRect(origin: .zero, size: img.size))
NSGraphicsContext.restoreGraphicsState()
try! rep.tiffRepresentation!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
