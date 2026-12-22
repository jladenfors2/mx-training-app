import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Photos are saved as JPEG in Documents/Bilder (folder name kept from version 1.0 so existing photos still load).
enum PhotoStorage {
    static var directory: URL {
        URL.documentsDirectory.appending(path: "Bilder", directoryHint: .isDirectory)
    }

    static func url(for fileName: String) -> URL {
        directory.appending(path: fileName)
    }

    /// Only names of files directly in the folder – never a path out of it.
    private static func isFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/")
    }

    static func delete(_ fileName: String) {
        guard isFileName(fileName) else { return }
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    #if canImport(UIKit)
    static func save(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.75) else { return nil }
        let name = "\(UUID().uuidString).jpg"
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url(for: name), options: .atomic)
            return name
        } catch {
            print("Couldn't save the photo: \(error)")
            return nil
        }
    }

    static func load(_ fileName: String) -> UIImage? {
        guard isFileName(fileName) else { return nil }
        return UIImage(contentsOfFile: url(for: fileName).path())
    }
    #endif
}

#if canImport(UIKit)
extension UIImage {
    /// Scales the photo down and redraws it upright (orientation `.up`).
    func preparedForStorage(maxDimension: CGFloat = 1600) -> UIImage {
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Plain 8-bit sRGB – Vision misreads photos in extended colour range.
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
#endif
