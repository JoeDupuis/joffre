import ActivityKit
import UIKit
import UserNotifications
import WebKit

@MainActor
final class Calls: NSObject {
    static let shared = Calls()
    private static let question = "call question"

    var trusts: ((URL?) -> Bool)?

    private(set) var ongoing = false
    private var card: Activity<CallCard>?
    private var asking = false
    private var work: Task<Void, Never>?

    func start() {
        end()
        NotificationCenter.default.addObserver(self, selector: #selector(closing), name: UIApplication.willTerminateNotification, object: nil)
    }

    func end() {
        show(nil)
    }

    func settle() async {
        await work?.value
    }

    private func show(_ call: CallCard.ContentState?) {
        ongoing = call != nil
        let before = work
        work = Task {
            await before?.value
            await put(call)
        }
    }

    private func put(_ call: CallCard.ContentState?) async {
        guard let call else {
            card = nil
            asking = false
            forgetQuestion()
            return await CallCard.endAll()
        }

        let content = ActivityContent(state: call, staleDate: nil)
        let rings = call.question && !asking && UIApplication.shared.applicationState != .active
        asking = call.question
        if !asking { forgetQuestion() }
        if let card, card.activityState == .active {
            let alert = AlertConfiguration(title: "\(call.title)", body: "\(call.body)", sound: .default)
            await card.update(content, alertConfiguration: rings ? alert : nil)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            card = try? Activity.request(attributes: CallCard(), content: content)
            if rings { await ask(call) }
        } else if rings {
            await ask(call)
        }
    }

    private func ask(_ call: CallCard.ContentState) async {
        let words = UNMutableNotificationContent()
        words.title = call.title
        words.body = call.body
        words.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.question, content: words, trigger: nil))
    }

    private func forgetQuestion() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.question])
    }

    @objc private func closing() {
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await CallCard.endAll()
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }
}

extension Calls: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, trusts?(message.frameInfo.request.url) == true, let request = message.body as? [String: Any] else { return }
        guard let alert = request["alert"] as? [String: Any], let title = alert["title"] as? String, let hangUp = alert["hangUp"] as? String else { return end() }

        show(CallCard.ContentState(title: title, body: alert["body"] as? String ?? "", hangUp: hangUp, question: alert["question"] as? Bool ?? false))
    }
}
