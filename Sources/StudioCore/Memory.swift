/// Số trang bộ nhớ thô từ hệ thống (vm_statistics64).
public struct MemoryPages: Equatable, Sendable {
    public var internalPages: UInt64   // bộ nhớ ẩn danh của app
    public var purgeable: UInt64
    public var external: UInt64        // cache file
    public var wired: UInt64
    public var compressed: UInt64

    public init(internalPages: UInt64, purgeable: UInt64, external: UInt64,
                wired: UInt64, compressed: UInt64) {
        self.internalPages = internalPages; self.purgeable = purgeable
        self.external = external; self.wired = wired; self.compressed = compressed
    }
}

public struct MemoryUsage: Equatable, Sendable {
    public var total: UInt64
    public var used: UInt64
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var cached: UInt64

    public init(total: UInt64, used: UInt64, app: UInt64, wired: UInt64,
                compressed: UInt64, cached: UInt64) {
        self.total = total; self.used = used; self.app = app
        self.wired = wired; self.compressed = compressed; self.cached = cached
    }

    public static let zero = MemoryUsage(total: 0, used: 0, app: 0, wired: 0, compressed: 0, cached: 0)

    public var fraction: Double { total == 0 ? 0 : min(1, Double(used) / Double(total)) }
}

public enum MemoryCalculator {
    /// Công thức giống Activity Monitor: Used = App + Wired + Compressed.
    public static func usage(pages: MemoryPages, pageSize: UInt64, totalBytes: UInt64) -> MemoryUsage {
        let appPages = pages.internalPages > pages.purgeable ? pages.internalPages - pages.purgeable : 0
        let app = appPages * pageSize
        let wired = pages.wired * pageSize
        let compressed = pages.compressed * pageSize
        let used = min(totalBytes, app + wired + compressed)
        let cached = (pages.external + pages.purgeable) * pageSize
        return MemoryUsage(total: totalBytes, used: used, app: app, wired: wired,
                           compressed: compressed, cached: cached)
    }
}
