// The optional place photo (REQ-PLC-006): stored downscaled in `Place.photo` on the device only
// (REQ-PLC-004) and drawn as a small round window with a white ring in the bottom trailing corner of
// the sky, on the hill. Shared by the app (panel, Their day, Settings) and the widget (small, medium,
// StandBy). Lock-screen widgets, the sky card and every request leave it out.
import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

public enum PlacePhoto {
    public enum Failure: Error, Equatable {
        /// The picked data is not an image ImageIO can read.
        case unreadable
    }

    /// Long side of the stored image, in pixels.
    public static let maxPixelSize = 512

    /// JPEG with the long side at most `maxPixel` pixels, upright (EXIF orientation applied), without
    /// metadata such as location. Nil when the data is not an image.
    public static func downscaled(_ data: Data, maxPixel: Int = maxPixelSize, quality: Double = 0.82) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    private static let cache: NSCache<NSData, UIImage> = {
        let c = NSCache<NSData, UIImage>()
        c.countLimit = 24
        return c
    }()

    /// The decoded image, cached so a list of panels does not decode on every redraw.
    public static func image(_ data: Data) -> UIImage? {
        let key = data as NSData
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// The round window: the photo filled into a circle with a white ring and a soft shadow. Decorative
/// for VoiceOver (the panel's label already names the person).
public struct PlacePhotoWindow: View {
    public var image: UIImage
    public var diameter: CGFloat

    public init(image: UIImage, diameter: CGFloat) {
        self.image = image
        self.diameter = diameter
    }

    public var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .overlay { Circle().strokeBorder(Color.white, lineWidth: max(2, (diameter * 0.06).rounded())) }
            .shadow(color: .black.opacity(0.28), radius: 3, x: 0, y: 1)
            .accessibilityHidden(true)
    }
}

/// Fills the sky and puts the photo window in its bottom trailing corner, resting on the hill. Draws
/// nothing without a photo, so the no-photo sky is unchanged.
public struct SkyPhotoLayer: View {
    public var photo: Data?
    /// 1 everywhere except the small widget, where the window would pull attention from the time.
    public var scale: CGFloat

    public init(photo: Data?, scale: CGFloat = 1) {
        self.photo = photo
        self.scale = scale
    }

    /// Owner review 2026-12-11: the small widget's window is about 20% smaller.
    public static let smallWidgetScale: CGFloat = 0.8

    /// About 30% of the sky's height, between 32 and 72 pt.
    public static func diameter(forSkyHeight height: CGFloat) -> CGFloat {
        min(72, max(32, (height * 0.3).rounded()))
    }

    /// Gap below the window: it rests on the hill, which takes the bottom 22% of the sky.
    public static func bottomInset(forSkyHeight height: CGFloat) -> CGFloat {
        (height * 0.05).rounded()
    }

    /// Gap on the trailing side, proportional to the window.
    public static func trailingInset(diameter: CGFloat) -> CGFloat {
        (diameter * 0.4).rounded()
    }

    /// Space text along the bottom should leave free on the trailing side when a photo is shown.
    public static let textReserve: CGFloat = 80

    public var body: some View {
        if let photo, let image = PlacePhoto.image(photo) {
            GeometryReader { proxy in
                let d = (Self.diameter(forSkyHeight: proxy.size.height) * scale).rounded()
                PlacePhotoWindow(image: image, diameter: d)
                    .padding(.trailing, Self.trailingInset(diameter: d))
                    .padding(.bottom, Self.bottomInset(forSkyHeight: proxy.size.height))
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomTrailing)
            }
            .accessibilityHidden(true)
        }
    }
}

/// The photo in a list row (Settings, People), or a neutral person symbol without one.
public struct PlacePhotoThumbnail: View {
    public var photo: Data?
    public var diameter: CGFloat

    public init(photo: Data?, diameter: CGFloat) {
        self.photo = photo
        self.diameter = diameter
    }

    public var body: some View {
        Group {
            if let photo, let image = PlacePhoto.image(photo) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: diameter * 0.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.secondary.opacity(0.15))
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
