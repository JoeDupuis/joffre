import UIKit
import UserNotifications
import WebKit

@MainActor
final class Alerts: NSObject {
    static let shared = Alerts()

    var moved: (() -> Void)?
    var trusts: ((URL?) -> Bool)?
    var open: ((String) -> Void)? {
        didSet { openTapped() }
    }

    private let center = UNUserNotificationCenter.current()
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var tapped: String?

    private var wanted: Bool {
        get { UserDefaults.standard.bool(forKey: "alertsWanted") }
        set { UserDefaults.standard.set(newValue, forKey: "alertsWanted") }
    }
    private var address: String? {
        get { UserDefaults.standard.string(forKey: "alertsAddress") }
        set { UserDefaults.standard.set(newValue, forKey: "alertsAddress") }
    }

    func start() {
        center.delegate = self
        if wanted { UIApplication.shared.registerForRemoteNotifications() }
    }

    func registered(_ token: Data) {
        guard wanted else { return }

        let new = "https://api.push.apple.com/3/device/" + token.map { String(format: "%02x", $0) }.joined()
        let changed = address != new
        address = new
        if waiting.isEmpty && changed { moved?() }
        settle()
    }

    func failed() {
        settle()
    }

    private func settle() {
        let done = waiting
        waiting = []
        done.forEach { $0.resume() }
    }

    private func answer(_ action: String) async -> [String: Any] {
        if action == "enable" { await enable() }
        if action == "disable" { disable() }

        let subscription: Any = address.map { ["endpoint": $0] } ?? NSNull()
        return ["permission": await permission(), "subscription": subscription]
    }

    private func enable() async {
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }

        wanted = true
        address = nil
        let patience = Task {
            try await Task.sleep(for: .seconds(20))
            settle()
        }
        await withCheckedContinuation { done in
            waiting.append(done)
            UIApplication.shared.registerForRemoteNotifications()
        }
        patience.cancel()
        if address == nil { wanted = false }
    }

    private func disable() {
        wanted = false
        address = nil
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    private func permission() async -> String {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: "default"
        case .denied: "denied"
        default: "granted"
        }
    }

    private func clear(_ tag: String) async {
        let seen = await center.deliveredNotifications().map(\.request).filter { $0.content.threadIdentifier == tag }
        center.removeDeliveredNotifications(withIdentifiers: seen.map(\.identifier))
    }

    private func openTapped() {
        guard let open, let path = tapped else { return }

        tapped = nil
        open(path)
    }
}

extension Alerts: WKScriptMessageHandlerWithReply {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard message.frameInfo.isMainFrame, trusts?(message.frameInfo.request.url) == true, let request = message.body as? [String: Any], let action = request["action"] as? String else { return (nil, "refused") }

        if action == "seen" {
            if let tag = request["tag"] as? String { await clear(tag) }
            return (nil, nil)
        }
        if action == "settings" {
            if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { await UIApplication.shared.open(settings) }
            return (nil, nil)
        }
        return (await answer(action), nil)
    }
}

extension Alerts: @preconcurrency UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void) {
        show([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        tapped = response.notification.request.content.userInfo["path"] as? String
        openTapped()
        done()
    }
}
