import Foundation

actor MediaCache {
    private let directory: URL
    private let budget: Int64
    private var entries: [String: URL] = [:]
    private var sizes: [String: Int64] = [:]
    private var pending: [String: Task<URL, Error>] = [:]
    private var tokens: [String: UUID] = [:]
    private var allowed = Set<String>()
    private var closed = false

    init(budget: Int64, base: URL? = nil) throws {
        self.budget = budget
        let root = base ?? FileManager.default.temporaryDirectory.appendingPathComponent("OneDriveSlideshow", isDirectory: true)
        Self.removeAbandonedSessions(root)
        directory = root.appendingPathComponent("\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func retain(_ ids: Set<String>) {
        allowed = ids
        for (id, task) in pending where !ids.contains(id) { task.cancel() }
        for (id, url) in entries where !ids.contains(id) {
            try? FileManager.default.removeItem(at: url)
            entries.removeValue(forKey: id)
            sizes.removeValue(forKey: id)
        }
    }

    func fetch(_ item: MediaItem) async throws -> URL {
        guard !closed, allowed.contains(item.id) else { throw CancellationError() }
        if let url = entries[item.id] { return url }
        if let task = pending[item.id] {
            let token = tokens[item.id]
            do { return try await task.value }
            catch is CancellationError {
                if tokens[item.id] == token {
                    pending.removeValue(forKey: item.id)
                    sizes.removeValue(forKey: item.id)
                    tokens.removeValue(forKey: item.id)
                }
                try Task.checkCancellation()
                return try await fetch(item)
            }
        }
        guard item.bytes <= budget else {
            throw SlideshowError.message("\(item.name) is larger than the playback cache. Increase the cache limit in settings.")
        }
        guard sizes.values.reduce(0, +) + item.bytes <= budget else {
            throw SlideshowError.message("The current and next files exceed the cache limit. Increase it in settings.")
        }
        sizes[item.id] = item.bytes // Reserve space before yielding to another request.
        let target = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(item.url.pathExtension)
        let token = UUID()
        tokens[item.id] = token
        let limit = item.bytes
        let task = Task.detached(priority: .utility) {
            try await Self.copy(source: item.url, target: target, maximum: limit)
            return target
        }
        pending[item.id] = task
        do {
            let url = try await task.value
            guard tokens[item.id] == token else { throw CancellationError() }
            pending.removeValue(forKey: item.id)
            guard !closed, allowed.contains(item.id) else {
                try? FileManager.default.removeItem(at: url)
                sizes.removeValue(forKey: item.id)
                throw CancellationError()
            }
            entries[item.id] = url
            return url
        } catch {
            if tokens[item.id] == token {
                pending.removeValue(forKey: item.id)
                sizes.removeValue(forKey: item.id)
                tokens.removeValue(forKey: item.id)
            }
            throw error
        }
    }

    func stats() -> (count: Int, bytes: Int64) {
        (entries.count, entries.keys.reduce(0) { $0 + (sizes[$1] ?? 0) })
    }

    func close() async {
        closed = true
        let tasks = Array(pending.values)
        tasks.forEach { $0.cancel() }
        for task in tasks { _ = try? await task.value }
        pending.removeAll(); entries.removeAll(); sizes.removeAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private static func copy(source: URL, target: URL, maximum: Int64) async throws {
        let capacity = try? target.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        // The purgeable-capacity API may return zero when its helper is unavailable.
        let filesystem = try? FileManager.default.attributesOfFileSystem(forPath: target.deletingLastPathComponent().path)
        let free = (filesystem?[.systemFreeSize] as? NSNumber)?.int64Value
        let available = max(capacity?.volumeAvailableCapacityForImportantUsage ?? -1, free ?? -1)
        if available >= 0, available < maximum + 64 * 1_048_576 {
            throw SlideshowError.message("There is not enough free disk space to buffer this file. Free some space, then retry.")
        }
        let partial = target.appendingPathExtension("partial")
        defer { try? FileManager.default.removeItem(at: partial) }
        // A subprocess makes a stalled File Provider read cancellable without blocking the UI.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/cp")
        process.arguments = ["-X", source.path, partial.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try Task.checkCancellation()
        try process.run()
        let deadline = Date().addingTimeInterval(180)
        do {
            while process.isRunning {
                try Task.checkCancellation()
                if Date() > deadline { throw SlideshowError.message("OneDrive did not finish downloading \(source.lastPathComponent). Check your connection, then retry.") }
                let size = (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if Int64(size) > maximum { throw SlideshowError.message("The file grew beyond the cache limit. Increase the limit and retry.") }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        } catch {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            throw error
        }
        guard process.terminationStatus == 0 else {
            throw SlideshowError.message("Could not buffer \(source.lastPathComponent). Make sure OneDrive is running and the file is available, then retry.")
        }
        try Task.checkCancellation()
        let actual = Int64(try partial.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        guard actual <= maximum else { throw SlideshowError.message("This file exceeds the cache limit.") }
        try FileManager.default.moveItem(at: partial, to: target)
    }

    private static func removeAbandonedSessions(_ root: URL) {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
        for folder in folders {
            let parts = folder.lastPathComponent.split(separator: "-", maxSplits: 1)
            guard parts.count == 2, let pid = Int32(parts[0]), pid > 0,
                  UUID(uuidString: String(parts[1])) != nil,
                  (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  kill(pid, 0) != 0, errno == ESRCH else { continue }
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
