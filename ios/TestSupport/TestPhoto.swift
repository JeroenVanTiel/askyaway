import UIKit

/// A drawn stand-in for a person's photo (the fixtures folder is a locked contract, so no real
/// photo is committed): warm background, a face-like disc and shoulders. Deterministic per size.
enum TestPhoto {
    static func image(width: CGFloat = 1200, height: CGFloat = 1600) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            let c = ctx.cgContext
            let colors = [UIColor(red: 0.96, green: 0.80, blue: 0.62, alpha: 1).cgColor,
                          UIColor(red: 0.55, green: 0.33, blue: 0.40, alpha: 1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
            UIColor(red: 0.25, green: 0.30, blue: 0.45, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: width * 0.12, y: height * 0.62, width: width * 0.76, height: height * 0.6))
            UIColor(red: 0.86, green: 0.65, blue: 0.52, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: width * 0.3, y: height * 0.22, width: width * 0.4, height: width * 0.46))
            UIColor(red: 0.22, green: 0.16, blue: 0.14, alpha: 1).setFill()
            c.fillEllipse(in: CGRect(x: width * 0.28, y: height * 0.17, width: width * 0.44, height: width * 0.2))
        }
    }

    /// What PhotosPicker would hand over: a full-size JPEG.
    static func jpeg(width: CGFloat = 1200, height: CGFloat = 1600) -> Data {
        image(width: width, height: height).jpegData(compressionQuality: 0.9)!
    }
}
