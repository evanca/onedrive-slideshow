import Foundation
import ImageIO
import CoreServices
import AVFoundation

enum CaptureDate {
    static func read(url: URL, kind: MediaItem.Kind, values: URLResourceValues) async -> (Date, MediaItem.DateSource) {
        // Reading a dataless placeholder just for EXIF would hydrate the entire library.
        var info = stat()
        let local = lstat(url.path, &info) == 0 && (info.st_flags & UInt32(SF_DATALESS)) == 0
        if local, let date = await embedded(url: url, kind: kind) { return (date, .embedded) }
        // Camera names survive copying; Spotlight may use the import date when EXIF is absent.
        if let date = fromFilename(url.deletingPathExtension().lastPathComponent) { return (date, .filename) }
        if let item = MDItemCreateWithURL(nil, url as CFURL),
           let date = MDItemCopyAttribute(item, kMDItemContentCreationDate) as? Date {
            return (date, .indexed)
        }
        if let date = values.creationDate { return (date, .created) }
        return (values.contentModificationDate ?? .distantPast, .modified)
    }

    static func embedded(url: URL, kind: MediaItem.Kind) async -> Date? {
        if kind == .video {
            let asset = AVURLAsset(url: url)
            guard let metadata = try? await asset.load(.creationDate) else { return nil }
            if let date = try? await metadata.load(.dateValue) { return date }
            if let value = try? await metadata.load(.stringValue) { return ISO8601DateFormatter().date(from: value) }
            return nil
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String
        return parse(text + (offset ?? ""), format: offset == nil ? "yyyy:MM:dd HH:mm:ss" : "yyyy:MM:dd HH:mm:ssXXXXX")
    }

    static func fromFilename(_ name: String) -> Date? {
        // OneDrive camera uploads, IMG_20250102_123456, and ISO-style camera names.
        let patterns = [
            (#"(?<!\d)(\d{8})[_ -]?(\d{6})(?!\d)"#, "yyyyMMddHHmmss"),
            (#"(?<!\d)(\d{4}-\d{2}-\d{2})[ T_](\d{2}[.:-]\d{2}[.:-]\d{2})(?!\d)"#, "yyyyMMddHHmmss"),
            (#"(?<!\d)(\d{8})(?!\d)"#, "yyyyMMdd")
        ]
        for (pattern, format) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)),
                  let range = Range(match.range, in: name) else { continue }
            let digits = name[range].filter(\.isNumber)
            if let date = parse(digits, format: format), Calendar.current.component(.year, from: date) >= 1900 {
                return date
            }
        }
        return nil
    }

    static func parse(_ value: String, format: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        formatter.isLenient = false
        return formatter.date(from: value)
    }
}
