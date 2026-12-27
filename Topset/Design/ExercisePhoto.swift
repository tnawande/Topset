import ImageIO
import SwiftUI
import UIKit

/// Decodes bundled photos off the main thread at the size they are shown.
enum PhotoLoader {
    /// False when the app was built without the photos, which aren't part of the repository.
    static let hasPhotos = Bundle.main.url(forResource: "ExerciseImages", withExtension: nil) != nil

    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()  // NSCache is thread-safe

    static func cached(_ name: String, pixels: Int) -> UIImage? {
        cache.object(forKey: "\(name)@\(pixels)" as NSString)
    }

    @concurrent static func load(_ name: String, pixels: Int) async -> UIImage? {
        if let hit = cached(name, pixels: pixels) { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "ExerciseImages"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
              ] as CFDictionary) else { return nil }
        let result = UIImage(cgImage: image)
        cache.setObject(result, forKey: "\(name)@\(pixels)" as NSString)
        return result
    }
}

struct ExercisePhoto: View {
    let name: String?
    var pixels = 180
    /// Its initials are shown when there is no photo.
    var exercise = ""
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.raised
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if name == nil || !PhotoLoader.hasPhotos {
                Text(exercise.initials).numeral(.medium).foregroundStyle(Color.dim)
            }
        }
        .task(id: name) {
            guard let name else { image = nil; return }
            image = PhotoLoader.cached(name, pixels: pixels)
            if image == nil { image = await PhotoLoader.load(name, pixels: pixels) }
        }
        .accessibilityHidden(true)
    }
}

extension String {
    /// "Face Pull" is "FP" and "Pullups" is "PU".
    var initials: String {
        let letters = split(separator: " ").compactMap { word in word.first { $0.isLetter || $0.isNumber } }
        return (letters.count > 1 ? String(letters.prefix(2)) : String(prefix(2))).uppercased()
    }
}
