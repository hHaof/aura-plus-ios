import UIKit
import WebKit
import UserNotifications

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
        var stored: [String: String] = [:]
        for key in storageKeys { stored[key] = load(key) }
        let boot = "window.__auraSaved=" + json(stored) + ";window.__auraEnabled=" + (enabled ? "true" : "false") + ";"
        content.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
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
        view.load(URLRequest(url: URL(string: "aura://app/index.html")!))
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        refreshStatus()
        if openTasksWhenReady { openTasksWhenReady = false; showTasks() }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        decisionHandler(url?.scheme == "aura" && url?.host == "app" ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, url.host == "app",
              let root = Bundle.main.resourceURL?.appendingPathComponent("Web", isDirectory: true) else {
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
        case "status": refreshStatus()
        case "schedule": schedule(body)
        case "test": test(body)
        case "export":
            guard let data = body["value"] as? String, data.utf8.count <= 25_000_000 else { return }
            export(data, name: body["name"] as? String ?? "AURA-plus.json")
        default: break
        }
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
    private func sound(_ body: [String: Any]) -> UNNotificationSound? {
        guard body["sound"] as? Bool != false else { return nil }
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
            content.title = "AURA+ · Đến giờ nhiệm vụ"
            content.body = String(title.prefix(400))
            content.sound = sound(body)
            content.threadIdentifier = "aura-tasks"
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
        content.title = "AURA+ · Chuông thử"
        content.body = "Thông báo cục bộ của iPhone."
        content.sound = sound(body)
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
