import UIKit
import WebKit

/// 网页套壳：WKWebView 加载线上题库页面（与安卓版同一套 H5），
/// 额外补上 iOS 需要的东西：左缘右滑返回、下拉刷新、断网兜底页、备份文件导出。
final class WebViewController: UIViewController {

    /// 线上地址；想换域名只改这一行（或改成读取设置里的地址）
    private let homeURL = URL(string: "https://miyufeihua-quiz.surge.sh/")!

    private var webView: WKWebView!
    private let refreshControl = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .medium)
    /// 当前显示的是断网兜底页；此时下拉刷新要重新走网络，而不是 reload 本地 HTML
    private var showingOffline = false
    /// 弱引用包装：WKUserContentController 会强引用 handler，直接 add(self) 会让本页永远不释放
    private var bridgeHandler: ScriptBridge?

    deinit {
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "saveFile")
        bridgeHandler = nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.949, green: 0.961, blue: 0.976, alpha: 1)
        buildWebView()
        addEdgePanGesture()
        loadHome()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .default }
    override var prefersHomeIndicatorAutoHidden: Bool { false }

    // MARK: - 搭建

    private func buildWebView() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        bridgeHandler = ScriptBridge(target: self)
        if let bridgeHandler = bridgeHandler {
            config.userContentController.add(bridgeHandler, name: "saveFile")
        }
        config.userContentController.addUserScript(
            WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = .clear

        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        self.webView = webView

        refreshControl.tintColor = UIColor(red: 0.11, green: 0.62, blue: 0.45, alpha: 1)
        refreshControl.addTarget(self, action: #selector(onPullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.hidesWhenStopped = true
        view.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func addEdgePanGesture() {
        let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(onEdgePan(_:)))
        edge.edges = .left
        view.addGestureRecognizer(edge)
    }

    // MARK: - 加载

    private func loadHome() {
        showingOffline = false
        spinner.startAnimating()
        webView.load(URLRequest(url: homeURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 20))
    }

    @objc private func onPullToRefresh() {
        if showingOffline {
            loadHome()
        } else {
            webView.reload()
        }
    }

    /// 左缘右滑 = 页面返回（交给 H5 的 __onBack 判断，它说没得返回才走 WebView 历史）
    @objc private func onEdgePan(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let t = gesture.translation(in: view)
        guard t.x > 60, abs(t.y) < 90 else { return }
        goBack()
    }

    private func goBack() {
        let js = "(function(){try{return (typeof window.__onBack==='function') ? window.__onBack() : 'false'}catch(e){return 'false'}})()"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self else { return }
            let handled = (result as? String) == "true"
            if !handled, self.webView.canGoBack {
                self.webView.goBack()
            }
        }
    }

    // MARK: - 断网兜底

    private func showOffline() {
        spinner.stopAnimating()
        refreshControl.endRefreshing()
        showingOffline = true
        let html = """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
        <style>
        body{margin:0;height:100vh;display:flex;align-items:center;justify-content:center;
             background:#F2F5F9;color:#15243B;font-family:-apple-system,sans-serif;text-align:center}
        .box{padding:0 32px}
        h1{font-size:17px;margin:0 0 8px}
        p{font-size:13px;color:#7A889C;line-height:1.7;margin:0 0 20px}
        a{display:inline-block;padding:12px 28px;border-radius:14px;background:#1B9A6C;color:#fff;
          text-decoration:none;font-size:15px;font-weight:600}
        </style></head><body><div class="box">
        <h1>暂时连不上服务器</h1>
        <p>检查一下网络（校园网有时会拦 surge.sh），<br>或者先用浏览器版的离线缓存顶上</p>
        <a href="\(homeURL.absoluteString)">重新加载</a>
        </div></body></html>
        """
        webView.loadHTMLString(html, baseURL: homeURL)
    }
}

// MARK: - 导航 & 弹窗
extension WebViewController: WKNavigationDelegate, WKUIDelegate {

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
        refreshControl.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        spinner.stopAnimating()
        refreshControl.endRefreshing()
    }

    /// 网页进程被系统回收（内存吃紧）时别留白屏
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if showingOffline { return }
        spinner.startAnimating()
        webView.reload()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // 断网 / 域名被拦时给一个能重试的页面，而不是白屏
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled { return }
        showOffline()
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        // 站外链接（跳浏览器），避免壳里出不来
        if navigationAction.navigationType == .linkActivated,
           let host = url.host, host != homeURL.host {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // target="_blank" 之类，直接在壳里开
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if let host = url.host, host != homeURL.host {
                UIApplication.shared.open(url)
            } else {
                webView.load(navigationAction.request)
            }
        }
        return nil
    }
}

// MARK: - H5 与原生的小桥（备份导出）
extension WebViewController: WKScriptMessageHandler {

    /// 拦截页面里 <a download> 的备份导出：读成文本交给原生存文件并弹分享面板
    private static let bridgeScript = """
    (function () {
      if (window.__IOS_SHELL__) { return; }
      window.__IOS_SHELL__ = true;
      document.addEventListener('click', function (e) {
        var a = e.target && e.target.closest ? e.target.closest('a[download]') : null;
        if (!a) { return; }
        var href = a.getAttribute('href') || '';
        if (!href) { return; }
        e.preventDefault();
        e.stopPropagation();
        fetch(href).then(function (r) { return r.text(); }).then(function (text) {
          try {
            window.webkit.messageHandlers.saveFile.postMessage({
              name: a.getAttribute('download') || '刷题助手-备份.json',
              text: text
            });
          } catch (err) {}
        }).catch(function () {});
      }, true);
    })();
    """

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "saveFile",
              let body = message.body as? [String: Any],
              let text = body["text"] as? String else { return }

        let rawName = (body["name"] as? String) ?? "刷题助手-备份.json"
        let safeName = rawName.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            return
        }
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = share.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(share, animated: true)
    }
}

// MARK: - 弱引用桥

private final class ScriptBridge: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
