import AppKit
import AVFoundation
import Combine

@MainActor final class SlideshowModel: ObservableObject {
    @Published var sourceText = ""
    @Published var recursive = true
    @Published var photoSeconds = 6.0
    @Published var cacheGiB = 2
    @Published var muted = false { didSet { player?.isMuted = muted } }
    @Published var items: [MediaItem] = []
    @Published var index = 0
    @Published var displayed: MediaItem?
    @Published var image: NSImage?
    @Published var player: AVPlayer?
    @Published var isPlaying = false
    @Published var isScanning = false
    @Published var isBuffering = false
    @Published var status = "Choose a folder to begin"
    @Published var error: String?
    @Published var warnings: [String] = []
    @Published var bufferCount = 0
    @Published var bufferBytes: Int64 = 0
    @Published var folder: URL?

    private var cache: MediaCache?
    private var loadTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var scanTask: Task<ScanResult, Error>?
    private var timerTask: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var playbackID = UUID()
    private var sessionID = UUID()
    private var securityURL: URL?
    private var activity: NSObjectProtocol?
    var budget: Int64 { Int64(cacheGiB) * 1_073_741_824 }
    var fallbackCount: Int { items.filter(\.isFallbackDate).count }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use this folder"
        panel.message = "Select a folder in your local OneDrive. Subfolders are included by default."
        panel.directoryURL = folder ?? FolderResolver.roots.first
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in self?.open(url) }
        }
    }

    func openSource() {
        do { open(try FolderResolver.resolve(sourceText)) }
        catch { self.error = error.localizedDescription }
    }

    func open(_ url: URL) {
        stop()
        sessionID = UUID()
        let session = sessionID
        securityURL = url.startAccessingSecurityScopedResource() ? url : nil
        folder = url; sourceText = url.path
        error = nil; warnings = []; items = []; displayed = nil; image = nil; index = 0
        isScanning = true; status = "Reading folders and dates…"
        let includeSubfolders = recursive
        let scan = Task.detached(priority: .userInitiated) { try await MediaScanner.scan(folder: url, recursive: includeSubfolders) }
        scanTask = scan
        loadTask = Task {
            do {
                let result = try await scan.value
                guard sessionID == session, !Task.isCancelled else { return }
                items = result.items; warnings = result.warnings; isScanning = false
                guard !items.isEmpty else { status = "No photos or videos in this folder"; return }
                cache = try MediaCache(budget: budget)
                status = "\(items.count) memories, oldest first"
                show(0, play: true)
            } catch {
                guard sessionID == session, !Task.isCancelled else { return }
                isScanning = false
                self.error = "Could not read this folder. Choose it with the folder picker to grant access.\n\(error.localizedDescription)"
                status = "Folder unavailable"
            }
        }
    }

    func show(_ requested: Int, play: Bool? = nil) {
        guard !items.isEmpty, let cache else { return }
        let targetIndex = (requested % items.count + items.count) % items.count
        index = targetIndex
        let item = items[targetIndex]
        let shouldPlay = play ?? isPlaying
        loadTask?.cancel(); prefetchTask?.cancel(); timerTask?.cancel()
        player?.pause()
        isPlaying = shouldPlay; isBuffering = true; error = nil
        status = "Buffering \(item.name)…"
        playbackID = UUID()
        let request = playbackID
        let protected = displayed
        let plan = BufferPlan.make(items: items, index: targetIndex, photoSeconds: photoSeconds,
                                   budget: budget, protected: protected)
        loadTask = Task {
            var retained = Set(plan.map(\.id)); retained.insert(item.id)
            if let protected { retained.insert(protected.id) }
            await cache.retain(retained)
            do {
                let local = try await cache.fetch(item)
                try Task.checkCancellation()
                if protected == nil {
                    for upcoming in plan.dropFirst().prefix(2) {
                        status = "Preparing the starting buffer…"
                        do { _ = try await cache.fetch(upcoming) }
                        catch is CancellationError { throw CancellationError() }
                        catch { warnings.append("Could not prebuffer \(upcoming.name): \(error.localizedDescription)") }
                        try Task.checkCancellation()
                    }
                }
                let nextImage: NSImage? = item.kind == .photo
                    ? try await Task.detached { try MediaLoader.photo(local) }.value : nil
                let nextPlayer = item.kind == .video ? try await MediaLoader.video(local) : nil
                guard request == playbackID, !Task.isCancelled else { return }
                removeObservers()
                image = nextImage; player = nextPlayer; displayed = item
                player?.isMuted = muted
                observeVideo()
                isBuffering = false; status = "Ready"
                if isPlaying { resumeMedia() }
                startPrefetch(cache: cache, request: request)
            } catch is CancellationError { }
            catch {
                guard request == playbackID else { return }
                isBuffering = false; isPlaying = false
                self.error = error.localizedDescription
                status = "Playback paused"
                endActivity()
            }
        }
    }

    private func startPrefetch(cache: MediaCache, request: UUID) {
        let plan = BufferPlan.make(items: items, index: index, photoSeconds: photoSeconds, budget: budget)
        prefetchTask = Task {
            await cache.retain(Set(plan.map(\.id)))
            for item in plan {
                guard !Task.isCancelled, request == playbackID else { return }
                do { _ = try await cache.fetch(item) }
                catch is CancellationError { return }
                catch { status = "Next file needs attention: \(error.localizedDescription)"; break }
                let stats = await cache.stats()
                bufferCount = stats.count; bufferBytes = stats.bytes
            }
        }
    }

    func togglePlayback() {
        guard displayed != nil || !items.isEmpty else { return }
        isPlaying.toggle()
        if isPlaying {
            if error != nil { show(index, play: true) }
            else if !isBuffering { resumeMedia() }
        } else { timerTask?.cancel(); player?.pause(); endActivity() }
    }

    private func resumeMedia() {
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled], reason: "Playing a slideshow")
        }
        if let player {
            if let item = player.currentItem, player.currentTime() >= item.duration { player.seek(to: .zero) }
            player.play()
        } else {
            timerTask?.cancel()
            let delay = photoSeconds
            timerTask = Task {
                do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
                catch { return }
                if isPlaying, !isBuffering { show(index + 1) }
            }
        }
    }

    private func observeVideo() {
        guard let item = player?.currentItem else { return }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in guard let self, self.isPlaying else { return }; self.show(self.index + 1) }
        }
        failureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false; self?.error = "This video could not finish playing. Retry or skip it."
                self?.endActivity()
            }
        }
    }

    func changeTiming() { if isPlaying && !isBuffering { resumeMedia() } }
    func reload() { if let folder { open(folder) } }
    func fullScreen() { NSApplication.shared.keyWindow?.toggleFullScreen(nil) }
    private func removeObservers() {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        endObserver = nil; failureObserver = nil
    }
    private func endActivity() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    func stop() {
        playbackID = UUID(); sessionID = UUID()
        scanTask?.cancel(); loadTask?.cancel(); prefetchTask?.cancel(); timerTask?.cancel()
        isPlaying = false; isBuffering = false; isScanning = false
        player?.pause(); player = nil; removeObservers(); endActivity()
        if let cache { Task { await cache.close() } }; cache = nil
        bufferCount = 0; bufferBytes = 0
        items = []; displayed = nil; image = nil; status = "Choose a folder to begin"
        securityURL?.stopAccessingSecurityScopedResource(); securityURL = nil
    }

    func shutdown() async {
        let closing = cache
        stop()
        await closing?.close()
    }
}
