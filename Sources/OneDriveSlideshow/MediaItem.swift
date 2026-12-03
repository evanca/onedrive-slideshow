import Foundation

struct MediaItem: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case photo, video }
    enum DateSource: String, Sendable {
        case embedded = "Capture date", indexed = "Indexed capture date"
        case filename = "Camera filename", created = "File creation date", modified = "File modification date"
    }
    let url: URL
    let kind: Kind
    let date: Date
    let dateSource: DateSource
    let bytes: Int64
    var id: String { url.path }
    var name: String { url.lastPathComponent }
    var isFallbackDate: Bool { dateSource == .created || dateSource == .modified }

    static func kind(for url: URL) -> Kind? {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "gif", "bmp", "webp": return .photo
        case "mov", "mp4", "m4v": return .video
        default: return nil
        }
    }
}

enum SlideshowError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}
