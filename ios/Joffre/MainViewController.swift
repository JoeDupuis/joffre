import UIKit
import WebKit

final class MainViewController: UIViewController {
    private let site = URL(string: Bundle.main.object(forInfoDictionaryKey: "JoffreSite") as! String)!
    private let otherSite = URL(string: Bundle.main.object(forInfoDictionaryKey: "JoffreOtherSite") as! String)!

    private lazy var page = makePage()
    private let topStrip = UIView()
    private let wall = UIView(frame: CGRect(x: 0, y: -1000, width: 0, height: 1000))
    private let tabs = UITabBar()
    private let cover = CoverView()
    private lazy var offline = OfflineView { [weak self] in self?.retry() }

    private lazy var address = site
    private var pageReady = false
    private var failed = false
    private var pageLost = false
    private var crashes = 0
    private var openedAt = Date.distantPast

    override var preferredStatusBarStyle: UIStatusBarStyle { topStrip.backgroundColor?.isLight == false ? .lightContent : .darkContent }

    private var belowWindowButtons: UILayoutGuide {
        guard #available(iOS 26, *), traitCollection.userInterfaceIdiom == .pad else { return view.safeAreaLayoutGuide }

        return view.layoutGuide(for: .safeArea(cornerAdaptation: .vertical))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .teal
        topStrip.backgroundColor = .wall
        tabs.items = Tab.allCases.map(\.item)
        tabs.tintColor = .teal
        tabs.delegate = self
        tabs.isHidden = true
        offline.isHidden = true

        [page, tabs, topStrip, offline, cover].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        let top = belowWindowButtons.topAnchor
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: top),
            page.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topStrip.topAnchor.constraint(equalTo: view.topAnchor),
            topStrip.bottomAnchor.constraint(equalTo: top),
            topStrip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topStrip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabs.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tabs.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ] + [offline, cover].flatMap { full in
            [
                full.topAnchor.constraint(equalTo: view.topAnchor),
                full.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                full.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                full.trailingAnchor.constraint(equalTo: view.trailingAnchor)
            ]
        })

        NotificationCenter.default.addObserver(self, selector: #selector(cameBack), name: UIApplication.didBecomeActiveNotification, object: nil)
        Alerts.shared.trusts = { [weak self] in self?.ours($0) ?? false }
        Calls.shared.trusts = { [weak self] in self?.ours($0) ?? false }
        CallLine.hangUp = { [weak self] in await self?.hangUp() }
        CallLine.stay = { [weak self] in await self?.stay() }
        Calls.shared.canAsk = { [weak self] in self?.page.evaluateJavaScript("if (window.joffreCall) window.joffreCall.asks = \($0)") }
        load(address)
        Alerts.shared.moved = { [weak self] in self?.page.evaluateJavaScript("window.dispatchEvent(new Event('joffre:alerts'))") }
        Alerts.shared.open = { [weak self] in self?.visit($0) }
    }

    func open(_ link: URL) {
        guard ours(link), let parts = URLComponents(url: link, resolvingAgainstBaseURL: true) else { return }

        let path = parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        if isViewLoaded { visit(path) } else { address = URL(string: path, relativeTo: site)!.absoluteURL }
    }

    private func makePage() -> WKWebView {
        let settings = WKWebViewConfiguration()
        settings.allowsInlineMediaPlayback = true
        settings.defaultWebpagePreferences.preferredContentMode = .mobile
        settings.mediaTypesRequiringUserActionForPlayback = []
        settings.applicationNameForUserAgent = "Version/\(UIDevice.current.systemVersion) Mobile/15E148 Safari/604.1"

        let script = try! String(contentsOf: Bundle.main.url(forResource: "page", withExtension: "js")!, encoding: .utf8)
        settings.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        settings.userContentController.add(self, name: "joffreApp")
        settings.userContentController.addScriptMessageHandler(Alerts.shared, contentWorld: .page, name: "joffreAlerts")
        settings.userContentController.add(Calls.shared, name: "joffreCall")

        let page = WKWebView(frame: .zero, configuration: settings)
        page.navigationDelegate = self
        page.uiDelegate = self
        page.isOpaque = false
        page.backgroundColor = .teal
        page.underPageBackgroundColor = .teal
        page.scrollView.contentInsetAdjustmentBehavior = .never
        page.allowsBackForwardNavigationGestures = true
        page.allowsLinkPreview = false

        wall.backgroundColor = .wall
        wall.autoresizingMask = .flexibleWidth
        page.scrollView.insertSubview(wall, at: 0)
        #if DEBUG
        page.isInspectable = true
        #endif
        return page
    }

    private func load(_ url: URL) {
        address = url
        failed = false
        pageLost = false
        pageReady = false
        openedAt = Date()
        cover.layer.removeAllAnimations()
        cover.alpha = 1
        cover.isHidden = false
        offline.isHidden = true
        page.load(URLRequest(url: url))
    }

    private func retry() {
        crashes = 0
        load(address)
    }

    private func visit(_ path: String) {
        guard pageReady else { return load(URL(string: path, relativeTo: site)!.absoluteURL) }

        if address.path == path || (address.path.isEmpty && path == "/") {
            page.evaluateJavaScript("window.scrollTo({ top: 0, behavior: 'smooth' })")
        } else {
            page.callAsyncJavaScript("Turbo.visit(path)", arguments: ["path": path], in: nil, in: .page)
        }
    }

    private func hangUp() async {
        tellPage("hang-up")
        for _ in 0..<20 where Calls.shared.ongoing { try? await Task.sleep(for: .milliseconds(100)) }
        if Calls.shared.ongoing { cutCall() }
        await Calls.shared.settle()
    }

    private func stay() async {
        tellPage("stay")
        for _ in 0..<20 where Calls.shared.asking { try? await Task.sleep(for: .milliseconds(100)) }
        await Calls.shared.settle()
    }

    private func tellPage(_ answer: String) {
        page.evaluateJavaScript("window.dispatchEvent(new Event('joffre:\(answer)'))")
    }

    private func cutCall() {
        page.setMicrophoneCaptureState(.none)
        Calls.shared.end()
    }

    private func ours(_ url: URL?) -> Bool {
        [site, otherSite].contains { url?.scheme == $0.scheme && url?.host() == $0.host() && url?.port == $0.port }
    }

    private func openOutside(_ url: URL) {
        UIApplication.shared.open(url)
    }

    private func showScreen(path: String, showTabs: Bool, table: Bool) {
        if let tab = Tab.allCases.first(where: { $0.path == path }) {
            tabs.selectedItem = tabs.items?[tab.rawValue]
        }
        page.allowsBackForwardNavigationGestures = !table
        page.scrollView.bounces = !table
        moveTabs(shown: showTabs)
    }

    private func paint(wall wallColor: UIColor?, felt: UIColor?) {
        let (wallColor, felt) = (wallColor ?? .wall, felt ?? .teal)
        topStrip.backgroundColor = wallColor
        wall.backgroundColor = wallColor
        view.backgroundColor = felt
        page.backgroundColor = felt
        page.underPageBackgroundColor = felt
        tabs.tintColor = felt
        setNeedsStatusBarAppearanceUpdate()
    }

    private func speak(_ language: String) {
        guard Words.speak(language) else { return }

        zip(Tab.allCases, tabs.items ?? []).forEach { $1.title = $0.title }
        offline.speak()
    }

    private func moveTabs(shown: Bool) {
        if shown && tabs.isHidden {
            tabs.transform = CGAffineTransform(translationX: 0, y: tabs.bounds.height)
            tabs.isHidden = false
        }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            self.tabs.transform = shown ? .identity : CGAffineTransform(translationX: 0, y: self.tabs.bounds.height)
        } completion: { finished in
            if finished && !shown { self.tabs.isHidden = true }
        }
    }

    private func uncover() {
        UIView.animate(withDuration: 0.18, delay: 0, options: .beginFromCurrentState) {
            self.cover.alpha = 0
        } completion: { finished in
            if finished { self.cover.isHidden = true }
        }
    }

    private func showProblem() {
        failed = true
        pageReady = false
        offline.isHidden = false
        cover.isHidden = true
        moveTabs(shown: false)
    }

    private func reopen() {
        crashes = Date().timeIntervalSince(openedAt) < 20 ? crashes + 1 : 0
        if crashes > 1 { showProblem() } else { load(address) }
    }

    @objc private func cameBack() {
        if pageLost { reopen() }
    }
}

extension MainViewController: UITabBarDelegate {
    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        visit(Tab(rawValue: item.tag)!.path)
    }
}

extension MainViewController: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard !failed, ours(message.frameInfo.request.url), let screen = message.body as? [String: Any], let path = screen["path"] as? String else { return }

        pageReady = true
        if let current = page.url, ours(current) { address = current }
        speak(screen["language"] as? String ?? "")
        paint(wall: UIColor(hex: screen["wall"] as? String), felt: UIColor(hex: screen["felt"] as? String))
        uncover()
        showScreen(path: path, showTabs: screen["tabs"] as? Bool ?? false, table: screen["table"] as? Bool ?? false)
    }
}

extension MainViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame == true, let url = action.request.url, !ours(url), url.scheme != "about" else { return .allow }

        openOutside(url)
        return .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame, let answer = response.response as? HTTPURLResponse, answer.statusCode >= 500 else { return .allow }

        if ours(answer.url), answer.value(forHTTPHeaderField: "X-Joffre-Maintenance") != nil {
            showScreen(path: "", showTabs: false, table: false)
            return .allow
        }
        showProblem()
        return .cancel
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        pageReady = false
        Calls.shared.end()
        if let url = webView.url, ours(url) { address = url }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if !failed { uncover() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        stopped(by: error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        stopped(by: error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        pageReady = false
        pageLost = true
        Calls.shared.end()
        if UIApplication.shared.applicationState == .active { reopen() }
    }

    private func stopped(by error: Error) {
        let error = error as NSError
        if error.domain == NSURLErrorDomain && error.code != NSURLErrorCancelled { showProblem() }
    }
}

extension MainViewController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url else { return nil }

        if ours(url) { load(url) } else { openOutside(url) }
        return nil
    }

    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        frame.isMainFrame && ours(frame.request.url) ? .grant : .deny
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        _ = await ask(message, choices: [(Words.say("OK"), .default)])
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await ask(message, choices: [(Words.say("Cancel"), .cancel), (Words.say("OK"), .default)]) == 1
    }

    private func ask(_ message: String, choices: [(title: String, style: UIAlertAction.Style)]) async -> Int {
        guard presentedViewController == nil else { return 0 }

        return await withCheckedContinuation { answer in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            for (index, choice) in choices.enumerated() {
                alert.addAction(UIAlertAction(title: choice.title, style: choice.style) { _ in answer.resume(returning: index) })
            }
            present(alert, animated: true)
        }
    }
}
