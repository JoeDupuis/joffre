import ActivityKit
import UIKit
import UserNotifications
import WebKit

@MainActor
final class Calls: NSObject {
    static let shared = Calls()
    private static let question = "call question"

    var trusts: ((URL?) -> Bool)?
    var canAsk: ((Bool) -> Void)?

    private(set) var ongoing = false
    private(set) var asking = false
    private var card: Activity<CallCard>?
    private var rung = 0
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

    private func show(_ call: CallCard.ContentState?, rings: Int = 0) {
        ongoing = call != nil
        asking = call?.question == true
        let before = work
        work = Task {
            await before?.value
            await put(call, rings: rings)
        }
    }

    private func put(_ call: CallCard.ContentState?, rings: Int) async {
        guard let call else {
            card = nil
            rung = 0
            forgetQuestion()
            return await CallCard.endAll()
        }

        let content = ActivityContent(state: call, staleDate: nil)
        let loud = rings > rung && UIApplication.shared.applicationState != .active
        rung = rings
        if rings == 0 { forgetQuestion() }
        if let card, card.activityState == .active {
            let alert = AlertConfiguration(title: "\(call.title)", body: "\(call.body)", sound: .default)
            await card.update(content, alertConfiguration: loud ? alert : nil)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            card = try? Activity.request(attributes: CallCard(), content: content)
            watch(card)
            if loud { await ask(call) }
        } else if loud {
            await ask(call)
        }
        canAsk?(await reachable())
    }

    private func watch(_ card: Activity<CallCard>?) {
        guard let card else { return }

        Task {
            for await state in card.activityStateUpdates where state != .active { canAsk?(await reachable()) }
        }
    }

    private func reachable() async -> Bool {
        if card?.activityState == .active { return true }

        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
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

        let question = alert["question"] as? Bool ?? false
        show(CallCard.ContentState(title: title, body: alert["body"] as? String ?? "", hangUp: hangUp, stay: alert["stay"] as? String ?? "", question: question), rings: question ? alert["rings"] as? Int ?? 1 : 0)
    }
}
