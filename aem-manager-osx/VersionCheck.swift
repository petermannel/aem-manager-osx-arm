import Foundation

/// Finds the newest release of AEM Manager from the version tags of its GitHub repository.
enum VersionCheck {
    static let repository = "petermannel/aem-manager-osx-arm"
    static let tagsURL = URL(string: "https://api.github.com/repos/\(repository)/tags?per_page=100")!
    static let releasesPage = URL(string: "https://github.com/\(repository)/releases")!

    /// Tag names from the JSON of GitHub's tags endpoint, or nil if it is not a tag list.
    static func tagNames(fromJSON data: Data) -> [String]? {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        return list.compactMap { $0["name"] as? String }
    }

    /// The highest version among release tags like "v0.2.0" or "0.2.0", without the "v".
    /// Pre-releases ("v0.3.0-beta") and other tags are ignored.
    static func latestVersion(inTags tags: [String]) -> String? {
        tags.compactMap(releaseVersion).max { isNewer($1, than: $0) }
    }

    /// Compares dotted version numbers numerically; missing parts count as 0 ("0.2" == "0.2.0").
    static func isNewer(_ version: String, than other: String) -> Bool {
        let a = numbers(version), b = numbers(other)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func releaseVersion(_ tag: String) -> String? {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && Int($0) != nil })
        else { return nil }
        return version
    }

    private static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }
}
