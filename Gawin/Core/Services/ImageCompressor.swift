import UIKit

enum ImageCompressor {
    static let maxDimension: CGFloat = 1024
    static let jpegQuality: CGFloat = 0.7

    static func compress(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let resized = resize(image, maxDimension: maxDimension)
        return resized.jpegData(compressionQuality: jpegQuality)
    }

    static func compress(_ image: UIImage) -> Data? {
        let resized = resize(image, maxDimension: maxDimension)
        return resized.jpegData(compressionQuality: jpegQuality)
    }

    private static func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > maxDimension || size.height > maxDimension else { return image }

        let scale: CGFloat
        if size.width > size.height {
            scale = maxDimension / size.width
        } else {
            scale = maxDimension / size.height
        }

        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    static func thumbnail(_ data: Data, maxDimension: CGFloat = 200) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return resize(image, maxDimension: maxDimension)
    }
}
