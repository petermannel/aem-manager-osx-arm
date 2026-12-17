import Foundation

@MainActor func runVersionCheckTests() {
    section("Update check: release tags of the new repository")

    check(VersionCheck.tagsURL.absoluteString
            == "https://api.github.com/repos/petermannel/aem-manager-osx-arm/tags?per_page=100",
          "update check asks the new repository for its tags", VersionCheck.tagsURL.absoluteString)

    check(VersionCheck.latestVersion(inTags: ["v0.1.8", "v0.2.0", "v0.1.10"]) == "0.2.0",
          "highest release tag wins, regardless of order")
    check(VersionCheck.latestVersion(inTags: ["v0.1.9", "v0.1.10"]) == "0.1.10",
          "versions compare numerically, not as text")
    check(VersionCheck.latestVersion(inTags: ["0.3.0"]) == "0.3.0", "tag without 'v' is accepted")
    check(VersionCheck.latestVersion(inTags: ["v0.2.0", "v0.3.0-beta", "test", "v1.x"]) == "0.2.0",
          "pre-release and non-version tags are ignored")
    check(VersionCheck.latestVersion(inTags: []) == nil, "no tags -> nil")

    let json = Data(#"[{"name":"v0.1.8","commit":{}},{"name":"v0.2.1","commit":{}}]"#.utf8)
    check(VersionCheck.tagNames(fromJSON: json) == ["v0.1.8", "v0.2.1"], "tag names parsed from GitHub JSON")
    check(VersionCheck.tagNames(fromJSON: Data(#"{"message":"Not Found"}"#.utf8)) == nil,
          "error response -> nil")

    check(VersionCheck.isNewer("0.2.1", than: "0.2.0"), "0.2.1 is newer than 0.2.0")
    check(!VersionCheck.isNewer("0.2.0", than: "0.2.0"), "same version is not newer")
    check(!VersionCheck.isNewer("0.1.10", than: "0.2.0"), "0.1.10 is not newer than 0.2.0")
    check(!VersionCheck.isNewer("0.2", than: "0.2.0"), "0.2 equals 0.2.0, not newer")
}
