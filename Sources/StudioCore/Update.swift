import Foundation

/// Phiên bản 3 cấp + số build, so sánh được.
public struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let build: Int

    public init(major: Int, minor: Int, patch: Int, build: Int = 0) {
        self.major = major; self.minor = minor; self.patch = patch; self.build = build
    }

    /// "1.3" / "1.3.0" + build "7".
    public static func parse(_ version: String, build: String? = nil) -> AppVersion? {
        let parts = version.trimmingCharacters(in: .whitespaces).split(separator: ".").map { Int($0) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        let n = parts.map { $0! }
        return AppVersion(major: n[0], minor: n[1], patch: n.count > 2 ? n[2] : 0,
                          build: build.flatMap { Int($0) } ?? 0)
    }

    /// Tag GitHub "v1.3.0-b7" → 1.3.0 build 7.
    public static func parseTag(_ tag: String) -> AppVersion? {
        var t = tag.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let pieces = t.split(separator: "-", maxSplits: 1).map(String.init)
        guard let first = pieces.first else { return nil }
        var build: String?
        if pieces.count == 2, pieces[1].hasPrefix("b") { build = String(pieces[1].dropFirst()) }
        return parse(first, build: build)
    }

    public var short: String { "\(major).\(minor).\(patch)" }
    public var description: String { build > 0 ? "\(short) (build \(build))" : short }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        (a.major, a.minor, a.patch, a.build) < (b.major, b.minor, b.patch, b.build)
    }
}

public struct ReleaseAsset: Decodable, Equatable, Sendable {
    public let name: String
    public let downloadURL: URL
    public let size: Int

    enum CodingKeys: String, CodingKey { case name, downloadURL = "browser_download_url", size }
}

/// Bản phát hành từ GitHub API (`/releases/latest`).
public struct ReleaseInfo: Decodable, Equatable, Sendable {
    public let tag: String
    public let title: String?
    public let notes: String
    public let pageURL: URL?
    public let assets: [ReleaseAsset]
    public let draft: Bool
    public let prerelease: Bool

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name", title = "name", notes = "body", pageURL = "html_url", assets, draft, prerelease
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tag = try c.decode(String.self, forKey: .tag)
        title = try? c.decodeIfPresent(String.self, forKey: .title)
        notes = ((try? c.decodeIfPresent(String.self, forKey: .notes)) ?? nil) ?? ""
        pageURL = (try? c.decodeIfPresent(URL.self, forKey: .pageURL)) ?? nil
        assets = ((try? c.decodeIfPresent([ReleaseAsset].self, forKey: .assets)) ?? nil) ?? []
        draft = ((try? c.decodeIfPresent(Bool.self, forKey: .draft)) ?? nil) ?? false
        prerelease = ((try? c.decodeIfPresent(Bool.self, forKey: .prerelease)) ?? nil) ?? false
    }

    public var version: AppVersion? { AppVersion.parseTag(tag) }

    /// File .zip dùng để tự cập nhật (giải nén nhanh, không cần mount).
    public var zipAsset: ReleaseAsset? { assets.first { $0.name.hasSuffix(".zip") } }
    public var dmgAsset: ReleaseAsset? { assets.first { $0.name.hasSuffix(".dmg") } }

    /// Có nên cập nhật lên bản này không. Bản thử (prerelease) chỉ khi người dùng bật "Nhận bản thử (beta)".
    public func isUpdate(over current: AppVersion, allowPrerelease: Bool = false) -> Bool {
        guard !draft, allowPrerelease || !prerelease, let v = version, zipAsset != nil else { return false }
        return v > current
    }
}

public enum ReleaseSelector {
    /// Chọn bản mới nhất có thể cài từ danh sách (GitHub `/releases`), hoặc nil nếu đang dùng bản mới nhất.
    public static func best(_ releases: [ReleaseInfo], over current: AppVersion, allowPrerelease: Bool) -> ReleaseInfo? {
        releases
            .filter { $0.isUpdate(over: current, allowPrerelease: allowPrerelease) }
            .max { ($0.version ?? current) < ($1.version ?? current) }
    }
}

/// Dòng ghi chú phát hành đã tách để hiển thị đẹp (tiêu đề / gạch đầu dòng / đoạn văn).
public enum NoteLine: Equatable, Sendable {
    case heading(String)
    case bullet(String, level: Int)
    case text(String)
}

public enum ReleaseNotes {
    public static func parse(_ markdown: String) -> [NoteLine] {
        markdown.components(separatedBy: .newlines).compactMap { raw in
            let indent = raw.prefix { $0 == " " }.count
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return nil }
            if line.hasPrefix("#") {
                return .heading(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces))
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                return .bullet(String(line.dropFirst(2)), level: indent >= 2 ? 1 : 0)
            }
            return .text(line)
        }
    }

    /// Tiêu đề mục gom thay đổi của các bản thử, chưa gắn số phiên bản.
    public static let unreleasedHeading = "Chưa phát hành"

    /// Lấy riêng phần của một phiên bản trong CHANGELOG ("## 1.3.0 …" tới "## " kế tiếp).
    /// Truyền `unreleasedHeading` để lấy mục "## Chưa phát hành".
    public static func section(of version: String, in changelog: String) -> String {
        var out: [String] = []
        var inside = false
        for line in changelog.components(separatedBy: .newlines) {
            if line.hasPrefix("## ") {
                if inside { break }
                let title = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                let head = title.split(separator: " ").first.map(String.init) ?? ""
                inside = head == version || title == version
                continue
            }
            if inside { out.append(line) }
        }
        return out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
