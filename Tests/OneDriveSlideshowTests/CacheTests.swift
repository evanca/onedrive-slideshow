import XCTest
@testable import OneDriveSlideshow

final class CacheTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    func testEvictionDeletesOnlyPlaybackCopiesAndCloseRemovesSession() async throws {
        let first = try item("one.jpg", bytes: 32)
        let second = try item("two.mov", bytes: 48)
        let cache = try MediaCache(budget: 100, base: root.appendingPathComponent("cache"))
        await cache.retain([first.id, second.id])
        let cachedFirst = try await cache.fetch(first)
        let cachedSecond = try await cache.fetch(second)
        XCTAssertEqual(try Data(contentsOf: cachedFirst), Data(repeating: 7, count: 32))
        await cache.retain([second.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: cachedFirst.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: cachedSecond.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.url.path))
        let stats = await cache.stats()
        XCTAssertEqual(stats.bytes, 48)
        await cache.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: cachedSecond.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.url.path))
    }

    func testConcurrentFetchesReuseOneCopyAndBudgetIsEnforced() async throws {
        let first = try item("one.mp4", bytes: 60)
        let second = try item("two.jpg", bytes: 60)
        let cache = try MediaCache(budget: 100, base: root.appendingPathComponent("cache"))
        await cache.retain([first.id, second.id])
        async let a = cache.fetch(first)
        async let b = cache.fetch(first)
        let urls = try await [a, b]
        XCTAssertEqual(urls[0], urls[1])
        do { _ = try await cache.fetch(second); XCTFail("Must not exceed the cache budget") }
        catch { XCTAssertTrue(error.localizedDescription.contains("cache limit")) }
        await cache.close()
    }

    func testOversizedOrMissingMediaDoesNotLeavePartialFiles() async throws {
        let large = try item("large.mov", bytes: 120)
        let missing = MediaItem(url: root.appendingPathComponent("missing.jpg"), kind: .photo, date: .now, dateSource: .created, bytes: 10)
        let cache = try MediaCache(budget: 100, base: root.appendingPathComponent("cache"))
        await cache.retain([large.id, missing.id])
        for item in [large, missing] {
            do { _ = try await cache.fetch(item); XCTFail("Invalid media must fail") } catch { }
        }
        let stats = await cache.stats()
        XCTAssertEqual(stats.count, 0); XCTAssertEqual(stats.bytes, 0)
        await cache.close()
    }

    func testLookaheadWrapsAndPreservesCurrentWithinBudget() throws {
        let a = try item("a.jpg", bytes: 40), b = try item("b.mov", bytes: 60), c = try item("c.jpg", bytes: 30)
        XCTAssertEqual(BufferPlan.make(items: [a, b, c], index: 2, photoSeconds: 6, budget: 100).map(\.name), ["c.jpg", "a.jpg"])
        XCTAssertEqual(BufferPlan.make(items: [a, b, c], index: 1, photoSeconds: 6, budget: 100, protected: a).map(\.name), ["b.mov"])
        XCTAssertEqual(BufferPlan.make(items: [a], index: 0, photoSeconds: 6, budget: 100).count, 1)
    }

    private func item(_ name: String, bytes: Int) throws -> MediaItem {
        let url = root.appendingPathComponent(name)
        try Data(repeating: 7, count: bytes).write(to: url)
        return MediaItem(url: url, kind: MediaItem.kind(for: url)!, date: .now, dateSource: .created, bytes: Int64(bytes))
    }
}
