import AppKit
import AVFoundation
import ImageIO

enum MediaLoader {
    static func photo(_ url: URL) throws -> NSImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3840,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            throw SlideshowError.message("This photo could not be decoded. Skip it to continue.")
        }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    @MainActor static func video(_ url: URL) async throws -> AVPlayer {
        let asset = AVURLAsset(url: url)
        guard try await asset.load(.isPlayable) else {
            throw SlideshowError.message("macOS cannot play this video’s codec. Skip it to continue.")
        }
        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.automaticallyWaitsToMinimizeStalling = true
        let deadline = Date().addingTimeInterval(20)
        while player.currentItem?.status == .unknown {
            try Task.checkCancellation()
            guard Date() < deadline else { throw SlideshowError.message("The video did not become ready. Retry or skip it.") }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        guard player.currentItem?.status == .readyToPlay else {
            throw player.currentItem?.error ?? SlideshowError.message("This video could not be opened.")
        }
        return player
    }
}
