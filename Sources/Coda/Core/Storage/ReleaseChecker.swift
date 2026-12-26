import Foundation

/// Looks up the latest GitHub release. iOS has no Sparkle, so Settings
/// offers a manual check that links to the release page for re-sideloading.
enum ReleaseChecker {
    enum UpdateError: LocalizedError {
        case noRelease
        var errorDescription: String? { "暂时查不到新版本（网络或 GitHub 限流），请稍后再检查更新。" }
    }

    struct Release {
        let version: String
        /// The release page (fallback download link).
        let url: URL
        /// Direct download URL of the iOS IPA asset, when present.
        let ipaURL: URL?
    }

    /// GitHub download mirrors for mainland-China networks, tried in order
    /// before the original URL.
    static let downloadMirrors = ["https://ghfast.top/", "https://gh-proxy.com/"]

    static func acceleratedURLs(for url: URL) -> [URL] {
        downloadMirrors.compactMap { URL(string: $0 + url.absoluteString) } + [url]
    }

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static func latest() async throws -> Release {
        do {
            var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(CodaIdentity.releaseRepository)/releases/latest")!)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            return try parseLatest(data: data, response: response)
        } catch {
            // The unauthenticated API rate-limits shared IPs (403), which
            // surfaced as NSURLError -1011. The releases Atom feed is not
            // rate-limited the same way; derive the IPA asset URL from the tag.
            return try await latestFromFeed()
        }
    }

    private static func latestFromFeed() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://github.com/\(CodaIdentity.releaseRepository)/releases.atom")!)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8),
              let tag = firstTag(in: text)
        else { throw UpdateError.noRelease }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let base = "https://github.com/\(CodaIdentity.releaseRepository)/releases"
        return Release(version: version,
                       url: URL(string: "\(base)/tag/\(tag)")!,
                       ipaURL: URL(string: "\(base)/download/\(tag)/Golia-iOS-\(version).ipa"))
    }

    /// First `<id>tag:github.com,2008:Repository/…/vX.Y.Z</id>` in the feed.
    private static func firstTag(in feed: String) -> String? {
        for line in feed.split(separator: "\n") where line.contains("Repository/") && line.contains("</id>") {
            let parts = line.split(separator: "/")
            if let last = parts.last {
                let tag = last.replacingOccurrences(of: "</id>", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if !tag.isEmpty { return tag }
            }
        }
        return nil
    }

    static func parseLatest(data: Data, response: URLResponse) throws -> Release {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 404 { throw UpdateError.noRelease }
        guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String,
              let html = obj["html_url"] as? String, let url = URL(string: html)
        else { throw ProviderRequestError.decoding("release") }
        let assets = obj["assets"] as? [[String: Any]] ?? []
        let ipa = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix(".ipa") == true }
        let ipaURL = (ipa?["browser_download_url"] as? String).flatMap(URL.init)
        return Release(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag,
                       url: url, ipaURL: ipaURL)
    }

    /// True when `remote` is newer than `local` (numeric dotted compare).
    static func isNewer(_ remote: String, than local: String) -> Bool {
        let a = remote.split(separator: ".").map { Int($0) ?? 0 }
        let b = local.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
