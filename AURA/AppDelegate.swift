import UIKit
import WebKit
import UserNotifications
import CryptoKit

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var controller: AuraController?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let root = AuraController()
        controller = root
        UNUserNotificationCenter.current().delegate = root
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = root
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

final class AuraController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, WKURLSchemeHandler, UNUserNotificationCenterDelegate {
    private var web: WKWebView!
    private let center = UNUserNotificationCenter.current()
    private let enabledKey = "AuraNativeRemindersEnabled"
    private let prefix = "aura-task-"
    private var ready = false
    private var openTasksWhenReady = false
    private var scheduleVersion = 0
    private struct OTAFile: Codable { let path: String; let sha256: String; let bytes: Int }
    private struct OTAManifest: Codable { let revision: Int; let minNative: Int; let files: [OTAFile] }
    private let nativeBuild = 3
    private let bundledRevision = 5
    private let otaBase = URL(string: "https://raw.githubusercontent.com/hHaof/aura-plus-ios/main/")!
    private var activeRevision = 5
    private var webRoot: URL?
    private var checkingUpdate = false
    private var checkedOnLaunch = false
    private var webReady = false
    private var pageGeneration = 0
    private var lastOTAStatus = "Đang dùng bản đi kèm."
    private var otaDirectory: URL { directory.appendingPathComponent("OTA", isDirectory: true) }
    private var bundledWeb: URL { Bundle.main.resourceURL!.appendingPathComponent("Web", isDirectory: true) }
    private let storageKeys = ["life-rpg-hao-v1", "life-rpg-notifications-v1"]
    private var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AURA", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    private func load(_ key: String) -> String? { try? String(contentsOf: directory.appendingPathComponent(key + ".json"), encoding: .utf8) }
    private func json(_ data: Any) -> String {
        guard let encoded = try? JSONSerialization.data(withJSONObject: data, options: [.fragmentsAllowed]), let string = String(data: encoded, encoding: .utf8) else { return "null" }
        // Escape JS line separators for older JavaScript engines.
        return string.replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.setURLSchemeHandler(self, forURLScheme: "aura")
        let content = configuration.userContentController
        selectWebOnLaunch()
        installBootScript(content)
        content.add(self, name: "aura")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 16/255, green: 20/255, blue: 28/255, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.bouncesZoom = false
        view.scrollView.pinchGestureRecognizer?.isEnabled = false
        web = view
        self.view = view
        reloadWeb()
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        refreshStatus()
        sendOTAStatus()
        if !checkedOnLaunch { checkedOnLaunch = true; Task { await checkUpdate(manual: false) } }
        if openTasksWhenReady { openTasksWhenReady = false; showTasks() }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        decisionHandler(url?.scheme == "aura" && url?.host == "app" ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, url.host == "app",
              let root = webRoot else {
            urlSchemeTask.didFailWithError(URLError(.badURL)); return
        }
        let path = url.path == "/" ? "/index.html" : url.path
        let candidate = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        guard candidate.path.hasPrefix(root.standardizedFileURL.path + "/"), let data = try? Data(contentsOf: candidate) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let types = ["html":"text/html", "js":"text/javascript", "css":"text/css", "webp":"image/webp", "png":"image/png", "json":"application/json", "m4a":"audio/mp4"]
        let mime = types[candidate.pathExtension.lowercased()] ?? "application/octet-stream"
        urlSchemeTask.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: mime.hasPrefix("text/") ? "utf-8" : nil))
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }
    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "save":
            guard let key = body["key"] as? String, storageKeys.contains(key), let value = body["value"] as? String, value.utf8.count <= 25_000_000 else { return }
            do { try Data(value.utf8).write(to: directory.appendingPathComponent(key + ".json"), options: .atomic) }
            catch { report(enabled, "Không lưu được dữ liệu. Hãy xuất bản sao lưu.") }
        case "enable":
            center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    UserDefaults.standard.set(granted, forKey: self.enabledKey)
                    self.report(granted, granted ? "Đã cấp quyền. Đang đặt lịch nhắc…" : "Chưa cấp quyền thông báo. Mở Cài đặt iPhone → AURA+ → Thông báo.", sync: granted)
                }
            }
        case "disable":
            scheduleVersion += 1
            UserDefaults.standard.set(false, forKey: enabledKey)
            removeOwned()
            report(false, "Đã tắt thông báo nhiệm vụ.")
        case "status": refreshStatus(); sendOTAStatus()
        case "webReady": webReady = true; sendOTAStatus()
        case "otaCheck": Task { await checkUpdate(manual: true) }
        case "otaApply": applyPending()
        case "otaRollback": revertBundled(message: "Đã quay về giao diện đi kèm app.")
        case "schedule": schedule(body)
        case "test": test(body)
        case "export":
            guard let data = body["value"] as? String, data.utf8.count <= 25_000_000 else { return }
            export(data, name: body["name"] as? String ?? "AURA-plus.json")
        default: break
        }
    }
    // OTA is restricted to the owner's GitHub repository and web resources.
    // No native binary, entitlements, or user records are downloaded or uploaded.
    private func installBootScript(_ content: WKUserContentController) {
        var stored: [String: String] = [:]
        for key in storageKeys { stored[key] = load(key) }
        let boot = "window.__auraSaved=" + json(stored) + ";window.__auraEnabled=" + (enabled ? "true" : "false") + ";window.__auraNativeBuild=" + String(nativeBuild) + ";"
        content.removeAllUserScripts()
        content.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    private func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private func validPath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, path.utf8.count <= 200, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.range(of: "^[A-Za-z0-9_.-]+$", options: .regularExpression) != nil }) else { return false }
        return ["html","js","css","json","png","webp","m4a"].contains((path as NSString).pathExtension.lowercased())
    }
    private func validManifest(_ m: OTAManifest) -> Bool {
        guard m.revision >= bundledRevision, m.revision <= 1_000_000, m.minNative >= 1, m.minNative <= nativeBuild,
              (1...200).contains(m.files.count), Set(m.files.map { $0.path }).count == m.files.count else { return false }
        let required = Set(["index.html","native.js","app.js","schedule.js","notify.js","style.css","pro.css"])
        guard required.isSubset(of: Set(m.files.map { $0.path })) else { return false }
        return m.files.allSatisfy { validPath($0.path) && (1...6_000_000).contains($0.bytes) && $0.sha256.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil } && m.files.reduce(0) { $0 + $1.bytes } <= 25_000_000
    }
    private func revisionRoot(_ rev: Int) -> URL { otaDirectory.appendingPathComponent("r" + String(rev), isDirectory: true) }
    private func verifiedRoot(_ rev: Int) -> URL? {
        guard rev > bundledRevision else { return nil }
        let root = revisionRoot(rev)
        guard let md = try? Data(contentsOf: root.appendingPathComponent("ota-manifest.json")),
              let m = try? JSONDecoder().decode(OTAManifest.self, from: md), m.revision == rev, validManifest(m) else { return nil }
        for f in m.files {
            guard let data = try? Data(contentsOf: root.appendingPathComponent(f.path)), data.count == f.bytes, digest(data) == f.sha256 else { return nil }
        }
        return root
    }
    private func selectWebOnLaunch() {
        let prefs = UserDefaults.standard
        let pending = prefs.integer(forKey: "AuraOTAPending")
        let active = prefs.integer(forKey: "AuraOTAActive")
        if pending > active, let root = verifiedRoot(pending) {
            activeRevision = pending; webRoot = root
            prefs.set(pending, forKey: "AuraOTAActive")
            prefs.removeObject(forKey: "AuraOTAPending")
        } else if let root = verifiedRoot(active) {
            activeRevision = active; webRoot = root
        } else {
            activeRevision = bundledRevision; webRoot = bundledWeb
            prefs.removeObject(forKey: "AuraOTAActive")
            prefs.removeObject(forKey: "AuraOTAPending")
        }
        lastOTAStatus = "Bản nội dung r" + String(activeRevision) + " · dùng offline"
    }
    private func reloadWeb() {
        ready = false; webReady = false; pageGeneration += 1
        let generation = pageGeneration
        installBootScript(web.configuration.userContentController)
        web.load(URLRequest(url: URL(string: "aura://app/index.html")!, cachePolicy: .reloadIgnoringLocalCacheData))
        DispatchQueue.main.asyncAfter(deadline: .now() + 18) { [weak self] in
            guard let self = self, self.pageGeneration == generation, !self.webReady, self.activeRevision > self.bundledRevision else { return }
            self.revertBundled(message: "Bản cập nhật không khởi động được. Đã khôi phục giao diện đi kèm.")
        }
    }
    private func sendOTAStatus() {
        let pending = UserDefaults.standard.integer(forKey: "AuraOTAPending")
        let data: [String: Any] = ["revision":activeRevision, "pending":pending > activeRevision, "busy":checkingUpdate, "message":lastOTAStatus]
        web?.evaluateJavaScript("window.auraOTAStatus?.(" + json(data) + ")")
    }
    private func otaGet(_ path: String, limit: Int) async throws -> Data {
        let url = otaBase.appendingPathComponent(path)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.scheme == "https", http.url?.host == "raw.githubusercontent.com", data.count <= limit else { throw URLError(.badServerResponse) }
        return data
    }
    private func checkUpdate(manual: Bool) async {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        lastOTAStatus = "Đang kiểm tra cập nhật…"; sendOTAStatus()
        defer { checkingUpdate = false; sendOTAStatus() }
        let fm = FileManager.default
        var stage: URL?
        do {
            let md = try await otaGet("ota/manifest.json", limit: 150_000)
            let m = try JSONDecoder().decode(OTAManifest.self, from: md)
            if m.minNative > nativeBuild { lastOTAStatus = "Phiên bản này cần IPA mới."; return }
            guard validManifest(m) else { throw URLError(.cannotDecodeContentData) }
            guard m.revision > max(activeRevision, UserDefaults.standard.integer(forKey: "AuraOTABlocked")) else { lastOTAStatus = "Đang dùng bản mới nhất · r" + String(activeRevision); return }
            if verifiedRoot(m.revision) != nil {
                UserDefaults.standard.set(m.revision, forKey: "AuraOTAPending")
                lastOTAStatus = "Bản r" + String(m.revision) + " đã tải. Áp dụng ngay hoặc mở lại app."
                return
            }
            let target = revisionRoot(m.revision)
            let temp = otaDirectory.appendingPathComponent("stage-" + UUID().uuidString, isDirectory: true)
            stage = temp
            try fm.createDirectory(at: temp, withIntermediateDirectories: true)
            for f in m.files {
                let dst = temp.appendingPathComponent(f.path)
                try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                var data: Data?
                for root in [webRoot ?? bundledWeb, bundledWeb] {
                    if let candidate = try? Data(contentsOf: root.appendingPathComponent(f.path)), candidate.count == f.bytes, digest(candidate) == f.sha256 { data = candidate; break }
                }
                if data == nil { data = try await otaGet("AURA/Web/" + f.path, limit: f.bytes) }
                guard let value = data, value.count == f.bytes, digest(value) == f.sha256 else { throw URLError(.cannotDecodeContentData) }
                try value.write(to: dst, options: .atomic)
            }
            try md.write(to: temp.appendingPathComponent("ota-manifest.json"), options: .atomic)
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: temp, to: target)
            stage = nil
            UserDefaults.standard.set(m.revision, forKey: "AuraOTAPending")
            lastOTAStatus = "Đã tải bản r" + String(m.revision) + ". Áp dụng ngay hoặc mở lại app."
        } catch {
            if let stage = stage { try? fm.removeItem(at: stage) }
            lastOTAStatus = manual ? "Chưa cập nhật được. Vẫn giữ bản offline hiện tại." : "Đang dùng bản offline r" + String(activeRevision)
        }
    }
    private func applyPending() {
        let pending = UserDefaults.standard.integer(forKey: "AuraOTAPending")
        guard pending > activeRevision, let root = verifiedRoot(pending) else { lastOTAStatus = "Không có bản cập nhật sẵn sàng."; sendOTAStatus(); return }
        activeRevision = pending; webRoot = root
        UserDefaults.standard.set(pending, forKey: "AuraOTAActive")
        UserDefaults.standard.removeObject(forKey: "AuraOTAPending")
        lastOTAStatus = "Đã áp dụng bản r" + String(pending)
        reloadWeb()
    }
    private func revertBundled(message: String) {
        if activeRevision > bundledRevision { UserDefaults.standard.set(activeRevision, forKey: "AuraOTABlocked") }
        UserDefaults.standard.removeObject(forKey: "AuraOTAActive")
        UserDefaults.standard.removeObject(forKey: "AuraOTAPending")
        activeRevision = bundledRevision; webRoot = bundledWeb; lastOTAStatus = message
        reloadWeb()
    }
    private func report(_ enabled: Bool, _ message: String, sync: Bool = false) {
        let data: [String: Any] = ["enabled": enabled, "message": message, "sync": sync]
        DispatchQueue.main.async { [weak self] in self?.web?.evaluateJavaScript("window.auraNativeStatus?.(" + (self?.json(data) ?? "null") + ")") }
    }
    private func refreshStatus() {
        center.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional || settings.authorizationStatus == .ephemeral
                if self.enabled && !authorized {
                    UserDefaults.standard.set(false, forKey: self.enabledKey)
                    self.removeOwned()
                }
                if self.enabled && authorized {
                    self.center.getPendingNotificationRequests { entries in
                        self.report(true, "Đã bật · \(entries.filter { $0.identifier.hasPrefix(self.prefix) }.count) lịch nhắc đang chờ" + (settings.soundSetting == .enabled ? "" : " · Âm thanh đang bị tắt trong iOS"))
                    }
                } else {
                    self.report(false, authorized ? "Chưa bật lịch nhắc nhiệm vụ." : "Bật thông báo để nhận chuông ngay cả khi app đóng.")
                }
            }
        }
    }
    private func removeOwned() {
        // This standalone bundle schedules task alarms only.
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
    private func sound(_ body: [String: Any], priority: Bool = false) -> UNNotificationSound? {
        guard body["sound"] as? Bool != false else { return nil }
        if priority { return UNNotificationSound(named: UNNotificationSoundName(rawValue: "black-priority.wav")) }
        let value = body["seconds"] as? Int ?? 10
        let n = [5, 10, 20].contains(value) ? value : 10
        return UNNotificationSound(named: UNNotificationSoundName(rawValue: "alarm\(n).wav"))
    }
    private func schedule(_ body: [String: Any]) {
        guard enabled, let events = body["events"] as? [[String: Any]] else { return }
        guard events.count <= 63 else { report(true, "Quá nhiều lịch nhắc. Tắt bớt để giữ tối đa 63 lịch và 1 chuông thử."); return }
        var requests: [UNNotificationRequest] = []
        for event in events {
            guard let id = event["id"] as? String, let title = event["title"] as? String, let time = event["time"] as? String else { continue }
            let parts = time.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { continue }
            var date = DateComponents()
            date.calendar = Calendar(identifier: .gregorian)
            date.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
            date.hour = parts[0]; date.minute = parts[1]
            if let weekday = event["weekday"] as? Int, (1...7).contains(weekday) { date.weekday = weekday }
            let content = UNMutableNotificationContent()
            let priority = event["priority"] as? Bool == true
            content.title = priority ? "AURA+ · ƯU TIÊN SỐ 1" : "AURA+ · Đến giờ nhiệm vụ"
            content.body = String(title.prefix(400))
            content.sound = sound(body, priority: priority)
            content.threadIdentifier = priority ? "aura-black-t" : "aura-tasks"
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: true)
            requests.append(UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger))
        }
        scheduleVersion += 1
        let version = scheduleVersion
        // Serial scheduling on main queue prevents stale changes from overwriting newer ones.
        center.removeAllPendingNotificationRequests()
        add(requests, index: 0, version: version, failures: 0)
    }
    private func add(_ requests: [UNNotificationRequest], index: Int, version: Int, failures: Int) {
        guard version == scheduleVersion, enabled else { return }
        guard index < requests.count else {
            report(true, failures == 0 ? "Đã đặt \(requests.count) lịch nhắc iOS · sử dụng offline" : "Đã đặt \(requests.count - failures)/\(requests.count) lịch nhắc. Có \(failures) lịch không đặt được.")
            return
        }
        center.add(requests[index]) { [weak self] error in
            DispatchQueue.main.async { self?.add(requests, index: index + 1, version: version, failures: failures + (error == nil ? 0 : 1)) }
        }
    }
    private func test(_ body: [String: Any]) {
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        let priority = body["priority"] as? Bool == true
        content.title = priority ? "AURA+ · ƯU TIÊN SỐ 1 (thử chuông)" : "AURA+ · Chuông thử"
        content.body = priority ? "BLACK T — QUAY VIDEO NGAY." : "Thông báo cục bộ của iPhone."
        content.sound = sound(body, priority: priority)
        let request = UNNotificationRequest(identifier: "aura-test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
        center.add(request) { [weak self] error in self?.report(true, error == nil ? "Đã đặt chuông thử sau 5 giây. Có thể khóa màn hình." : "Không tạo được chuông thử.") }
    }
    private func export(_ value: String, name: String) {
        let filename = URL(fileURLWithPath: name).lastPathComponent
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename.hasSuffix(".json") ? filename : "AURA-plus.json")
        do { try Data(value.utf8).write(to: url, options: .atomic) } catch { return }
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        share.popoverPresentationController?.sourceView = view
        share.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(share, animated: true)
    }
    private func showTasks() {
        if ready { web.evaluateJavaScript("window.auraNativeNotification?.()") }
        else { openTasksWhenReady = true }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in self?.showTasks() }
        completionHandler()
    }
}
