import AppKit
import Observation
import ClipCore

struct UpdateManifest: Decodable, Equatable {
    let version: String
    let url: String
    let notes: String?
}

/// Lightweight "is there a newer build?" checker.
///
/// Deliberately not Sparkle: real silent updating needs a signed feed and a
/// stable code identity, which an ad-hoc signed build does not have. This just
/// reads a JSON manifest and points the user at the download URL.
@MainActor
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    private(set) var available: UpdateManifest?
    private(set) var lastError: String?
    private(set) var isChecking = false
    private(set) var lastChecked: Date? = Preferences.lastUpdateCheck

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private init() {}

    /// `auto` checks are throttled to once a day and stay silent on failure.
    func check(auto: Bool) async {
        guard !isChecking else { return }

        let feed = Preferences.updateFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !feed.isEmpty, let url = URL(string: feed) else {
            if !auto { lastError = "还没有配置更新源地址。可在「设置 → 更新」里填写。" }
            return
        }

        if auto, let last = lastChecked, Date().timeIntervalSince(last) < 24 * 60 * 60 {
            return
        }

        isChecking = true
        defer { isChecking = false }

        do {
            // Update checks must never be answered from a cached manifest: raw
            // CDNs serve it with max-age=300, which would keep telling users
            // "up to date" for minutes after a release.
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let manifest = try JSONDecoder().decode(UpdateManifest.self, from: data)
            lastChecked = Date()
            Preferences.lastUpdateCheck = lastChecked
            lastError = nil

            if VersionComparator.isVersion(manifest.version, newerThan: currentVersion) {
                available = manifest
            } else {
                available = nil
            }
        } catch {
            lastError = "检查更新失败：\(error.localizedDescription)"
        }
    }

    /// Menu-driven check: always reports the outcome to the user.
    func checkInteractively() async {
        await check(auto: false)
        let alert = NSAlert()
        if let available {
            alert.messageText = "发现新版本 \(available.version)"
            alert.informativeText = available.notes ?? "当前版本 \(currentVersion)。"
            alert.addButton(withTitle: "下载")
            alert.addButton(withTitle: "稍后")
            if alert.runModal() == .alertFirstButtonReturn {
                openDownload()
            }
        } else if let lastError {
            alert.messageText = "检查更新失败"
            alert.informativeText = lastError
            alert.addButton(withTitle: "好")
            alert.runModal()
        } else {
            alert.messageText = "已是最新版本"
            alert.informativeText = "当前版本 \(currentVersion)。"
            alert.addButton(withTitle: "好")
            alert.runModal()
        }
    }

    func openDownload() {
        guard let available, let url = URL(string: available.url) else { return }
        NSWorkspace.shared.open(url)
    }
}
