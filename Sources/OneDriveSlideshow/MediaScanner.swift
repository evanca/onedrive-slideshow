import Foundation

struct ScanResult: Sendable { let items: [MediaItem]; let warnings: [String] }

enum MediaScanner {
    static func scan(folder: URL, recursive: Bool) async throws -> ScanResult {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
                                    .creationDateKey, .contentModificationDateKey, .fileSizeKey]
        // Distinguish an unreadable root from a genuinely empty folder.
        _ = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var warnings: [String] = []
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
        if !recursive { options.insert(.skipsSubdirectoryDescendants) }
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys,
            options: options, errorHandler: { url, _ in
                warnings.append("Could not read \(url.lastPathComponent)")
                return true
            }) else { throw SlideshowError.message("This folder could not be read. Choose it again to grant access.") }
        var items: [MediaItem] = []
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            do {
                let values = try url.resourceValues(forKeys: Set(keys))
                guard values.isSymbolicLink != true, values.isRegularFile == true,
                      let kind = MediaItem.kind(for: url) else { continue }
                let (date, source) = await CaptureDate.read(url: url, kind: kind, values: values)
                items.append(MediaItem(url: url, kind: kind, date: date, dateSource: source,
                                       bytes: Int64(values.fileSize ?? 0)))
            } catch is CancellationError { throw CancellationError() }
            catch { warnings.append("Could not read \(url.lastPathComponent)") }
        }
        items.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        return ScanResult(items: items, warnings: warnings)
    }
}
