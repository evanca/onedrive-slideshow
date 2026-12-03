import Foundation

enum BufferPlan {
    /// Two minutes of photos (or up to twenty-four mixed items), bounded by disk budget.
    static func make(items: [MediaItem], index: Int, photoSeconds: Double,
                     budget: Int64, protected: MediaItem? = nil) -> [MediaItem] {
        guard items.indices.contains(index) else { return [] }
        let count = min(items.count, max(3, min(24, Int(ceil(120 / max(photoSeconds, 1))))))
        var result: [MediaItem] = []
        var bytes = protected?.bytes ?? 0
        var seen = Set<String>()
        if let protected { seen.insert(protected.id) }
        for offset in 0..<count {
            let item = items[(index + offset) % items.count]
            let additional = seen.contains(item.id) ? 0 : item.bytes
            guard bytes + additional <= budget else { break }
            result.append(item)
            bytes += additional
            seen.insert(item.id)
        }
        return result
    }
}
