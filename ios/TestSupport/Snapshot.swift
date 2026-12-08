import SwiftUI
import UIKit
import XCTest

/// Renders SwiftUI views to bitmaps for pixel checks and snapshot tests. No third-party library.
enum SnapshotRenderer {
    @MainActor
    static func image<V: View>(_ view: V, size: CGSize, scale: CGFloat = 2,
                               colorScheme: ColorScheme = .light,
                               layoutDirection: LayoutDirection = .leftToRight,
                               dynamicType: DynamicTypeSize = .large,
                               locale: Locale = Locale(identifier: "en")) -> UIImage? {
        let content = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, colorScheme)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.dynamicTypeSize, dynamicType)
            .environment(\.locale, locale)
        // ImageRenderer returns nil (or an image without bitmap data) when its offscreen render fails,
        // which happened for single snapshots on the GPU-less CI simulator and never locally. Retry
        // with a fresh renderer after letting the run loop settle.
        for attempt in 0..<attempts {
            if attempt > 0 { RunLoop.main.run(until: Date().addingTimeInterval(0.25 * Double(attempt))) }
            let renderer = ImageRenderer(content: content)
            renderer.scale = scale
            renderer.isOpaque = true
            if let image = renderer.uiImage, image.pngData() != nil { return image }
        }
        return nil
    }

    static let attempts = 4
}

struct RGB: Equatable, CustomStringConvertible {
    var r: Int, g: Int, b: Int
    var description: String { String(format: "#%02X%02X%02X", r, g, b) }

    func isClose(to hex: String, tolerance: Int) -> Bool {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0
        return abs(r - (v >> 16 & 0xFF)) <= tolerance && abs(g - (v >> 8 & 0xFF)) <= tolerance && abs(b - (v & 0xFF)) <= tolerance
    }
}

extension UIImage {
    /// RGBA8 sRGB pixels, row-major.
    func rgbaBytes() -> (bytes: [UInt8], width: Int, height: Int)? {
        guard let cg = cgImage else { return nil }
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (bytes, w, h)
    }

    /// Pixel colour at bitmap coordinates (origin top-left).
    func rgb(x: Int, y: Int) -> RGB? {
        guard let (bytes, w, h) = rgbaBytes(), x >= 0, y >= 0, x < w, y < h else { return nil }
        let i = (y * w + x) * 4
        return RGB(r: Int(bytes[i]), g: Int(bytes[i + 1]), b: Int(bytes[i + 2]))
    }
}

/// Compares a rendered image with a committed reference PNG in `<test folder>/__Snapshots__/`.
/// A missing reference is recorded and the test fails once; set SNAPSHOT_RECORD=1 to re-record.
/// References are tied to the simulator model and OS used to record them (see ios/README.md).
@MainActor
func assertSnapshot<V: View>(_ view: V, size: CGSize, named name: String,
                             layoutDirection: LayoutDirection = .leftToRight,
                             dynamicType: DynamicTypeSize = .large,
                             locale: Locale = Locale(identifier: "en"),
                             perPixelTolerance: Int = 6, maxDifferingFraction: Double = 0.005,
                             file: StaticString = #filePath, line: UInt = #line) {
    guard let image = SnapshotRenderer.image(view, size: size, scale: 2, layoutDirection: layoutDirection,
                                             dynamicType: dynamicType, locale: locale),
          let png = image.pngData() else {
        let fitted = UIHostingController(rootView: view.environment(\.dynamicTypeSize, dynamicType))
            .sizeThatFits(in: size)
        XCTFail("could not render \(name) after \(SnapshotRenderer.attempts) attempts "
                + "(frame \(size), content fits in \(fitted))", file: file, line: line)
        return
    }
    let dir = URL(fileURLWithPath: "\(file)").deletingLastPathComponent().appendingPathComponent("__Snapshots__")
    let url = dir.appendingPathComponent("\(name).png")
    let record = ProcessInfo.processInfo.environment["SNAPSHOT_RECORD"] == "1"
    guard !record, let refData = try? Data(contentsOf: url), let ref = UIImage(data: refData) else {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? png.write(to: url)
        XCTFail("recorded snapshot \(name); re-run to compare", file: file, line: line)
        return
    }
    guard let a = image.rgbaBytes(), let b = ref.rgbaBytes(), a.width == b.width, a.height == b.height else {
        XCTFail("snapshot \(name) has a different size from the reference", file: file, line: line)
        return
    }
    var differing = 0
    for i in stride(from: 0, to: a.bytes.count, by: 4) {
        for c in 0..<3 where abs(Int(a.bytes[i + c]) - Int(b.bytes[i + c])) > perPixelTolerance {
            differing += 1
            break
        }
    }
    let fraction = Double(differing) / Double(a.width * a.height)
    if fraction > maxDifferingFraction {
        let failed = dir.appendingPathComponent("\(name).failed.png")
        try? png.write(to: failed)
        XCTFail("snapshot \(name) differs in \(String(format: "%.2f", fraction * 100))% of pixels; see \(failed.lastPathComponent)",
                file: file, line: line)
    }
}
