import ActivityKit
import UIKit
import WebKit

@MainActor
final class Calls: NSObject {
    static let shared = Calls()

    var trusts: ((URL?) -> Bool)?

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

    private func show(_ call: CallCard.ContentState?) {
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
            return await CallCard.endAll()
        }

        let content = ActivityContent(state: call, staleDate: nil)
        let rings = call.question && !asking && UIApplication.shared.applicationState != .active
        asking = call.question
        if let card, card.activityState == .active {
            let alert = AlertConfiguration(title: "\(call.title)", body: "\(call.body)", sound: .default)
            await card.update(content, alertConfiguration: rings ? alert : nil)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            card = try? Activity.request(attributes: CallCard(), content: content)
        }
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
