import XCTest
import ImageIO
import AppKit
@testable import OneDriveSlideshow

final class FolderAndDateTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    func testPersonalWebLinkMapsLibraryRootAndDecodesSpacesOnce() throws {
        let folder = root.appendingPathComponent("OD Documents/Photos/2025")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let result = try FolderResolver.resolve("https://onedrive.live.com/my?id=%2Fpersonal%2Fabc%2FDocuments%2FOD%20Documents%2FPhotos%2F2025&viewid=ignored", roots: [root])
        XCTAssertEqual(result, folder.resolvingSymlinksInPath())
    }

    func testTraversalAndForeignHostsAreRejected() {
        XCTAssertThrowsError(try FolderResolver.resolve("https://onedrive.live.com/my?id=/personal/abc/Documents/../secret", roots: [root]))
        XCTAssertThrowsError(try FolderResolver.resolve("https://evil.example/my?id=/personal/abc/Documents", roots: [root]))
        XCTAssertThrowsError(try FolderResolver.resolve("https://1drv.ms/shared-link", roots: [root]))
    }

    func testAmbiguousAccountDoesNotSilentlyChooseOne() throws {
        let second = root.appendingPathComponent("second")
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        XCTAssertThrowsError(try FolderResolver.resolve("https://onedrive.live.com/my?id=/personal/abc/Documents", roots: [root, second]))
    }

    func testCaptureDateWinsOverFilenameAndFilesAreRecursiveByDefaultCaller() async throws {
        let nested = root.appendingPathComponent("trip")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try jpeg(root.appendingPathComponent("IMG_20260101_120000.jpg"), date: "2024:02:03 12:00:00")
        try jpeg(nested.appendingPathComponent("IMG_20230101_120000.jpg"), date: "2025:04:05 12:00:00")
        try Data("ignored".utf8).write(to: root.appendingPathComponent("notes.txt"))
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: nested)
        let all = try await MediaScanner.scan(folder: root, recursive: true)
        XCTAssertEqual(all.items.map(\.name), ["IMG_20260101_120000.jpg", "IMG_20230101_120000.jpg"])
        XCTAssertEqual(all.items.map(\.dateSource), [.embedded, .embedded])
        let shallow = try await MediaScanner.scan(folder: root, recursive: false)
        XCTAssertEqual(shallow.items.count, 1)
    }

    func testCameraFilenameDatesAndInvalidDates() {
        XCTAssertEqual(CaptureDate.fromFilename("IMG_20250102_123456"), CaptureDate.parse("2025:01:02 12:34:56", format: "yyyy:MM:dd HH:mm:ss"))
        XCTAssertEqual(CaptureDate.fromFilename("2025-01-02 12.34.56"), CaptureDate.parse("2025:01:02 12:34:56", format: "yyyy:MM:dd HH:mm:ss"))
        XCTAssertNil(CaptureDate.fromFilename("IMG_20251345_296799"))
        XCTAssertNil(CaptureDate.fromFilename("holiday"))
    }

    func testFilenameDateSurvivesFreshImportWithoutExif() async throws {
        let url = root.appendingPathComponent("IMG_20250102_123456.png")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8,
                                      samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
        let result = try await MediaScanner.scan(folder: root, recursive: true)
        XCTAssertEqual(result.items.first?.dateSource, .filename)
        XCTAssertEqual(result.items.first?.date, CaptureDate.parse("2025:01:02 12:34:56", format: "yyyy:MM:dd HH:mm:ss"))
        XCTAssertEqual(try MediaLoader.photo(url).size, NSSize(width: 8, height: 8))
    }

    func testCorruptPhotoReportsDecodeError() throws {
        let url = root.appendingPathComponent("broken.jpg")
        try Data("not a photo".utf8).write(to: url)
        XCTAssertThrowsError(try MediaLoader.photo(url)) { error in
            XCTAssertTrue(error.localizedDescription.contains("could not be decoded"))
        }
    }

    func testEmptyFolderAndMissingFolderAreDifferent() async throws {
        let empty = try await MediaScanner.scan(folder: root, recursive: true)
        XCTAssertTrue(empty.items.isEmpty)
        do { _ = try await MediaScanner.scan(folder: root.appendingPathComponent("absent"), recursive: true); XCTFail("Missing folder must fail") }
        catch { }
    }

    private func jpeg(_ url: URL, date: String) throws {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8,
                                      samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, bitmap.cgImage!, [kCGImagePropertyExifDictionary:
            [kCGImagePropertyExifDateTimeOriginal: date]] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
