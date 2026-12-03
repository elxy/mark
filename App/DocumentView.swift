import MarkdownCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

extension UTType {
    static let markdown = UTType(importedAs: "net.daringfireball.markdown")
}

/// 只读的 Markdown 文档
struct MarkdownDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.markdown] }

    let text: String

    init(configuration: ReadConfiguration) throws {
        let name = configuration.file.preferredFilename ?? "(未知文件名)"
        Diagnostics.log("读取文稿：\(name) regularFile=\(configuration.file.isRegularFile) 符号链接=\(configuration.file.isSymbolicLink)")
        guard let data = configuration.file.regularFileContents else {
            Diagnostics.log("读取失败：FileWrapper 未返回内容 \(name)")
            throw NSError(domain: "com.markdownext.Mark", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "无法读取「\(name)」：文件内容为空或不可访问。诊断日志：\(Diagnostics.logURL.path)",
            ])
        }
        Diagnostics.log("读取成功：\(name) \(data.count) 字节")
        text = MarkdownRenderer.decodeText(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        throw CocoaError(.featureUnsupported)
    }
}

struct DocumentView: View {
    /// 当前渲染的 Markdown：初始来自文档，右键「重新载入」时从磁盘重读
    @State private var text: String
    let fileURL: URL?

    init(text: String, fileURL: URL?) {
        _text = State(initialValue: text)
        self.fileURL = fileURL
    }

    @AppStorage("zoom") private var zoom = 1.0
    @AppStorage(RenderSettings.themeKey, store: RenderSettings.defaults) private var theme = Theme.system
    @AppStorage(RenderSettings.appearanceKey, store: RenderSettings.defaults) private var appearance = Appearance.system
    @AppStorage(RenderSettings.fontKey, store: RenderSettings.defaults) private var bodyFont = BodyFont.theme
    @AppStorage(RenderSettings.contentWidthKey, store: RenderSettings.defaults) private var contentWidth = RenderSettings.defaultContentWidth
    @StateObject private var holder = WebViewHolder()
    @State private var html = ""

    var body: some View {
        MarkdownWebView(html: html, zoom: zoom, appearance: appearance, holder: holder)
            .frame(minWidth: 480, idealWidth: 820, minHeight: 360, idealHeight: 900)
            .background(WindowFrameMemory())
            .overlay(alignment: .topTrailing) {
                if holder.isSearching {
                    FindBar(holder: holder)
                }
            }
            .focusedSceneValue(\.webViewHolder, holder)
            .toolbar {
                if let fileURL {
                    ShareLink(item: fileURL) {
                        Label("共享", image: "ToolbarShare")
                    }
                    OpenWithControl(fileURL: fileURL)
                }
            }
            // 设置里切换配色时重新渲染
            .task(id: style) {
                html = render(text, style: style)
            }
            .onChange(of: holder.reloadToken) { _ in
                reloadFromDisk()
            }
            .onAppear {
                Diagnostics.log("文档视图已显示：\(fileURL?.path ?? "(无 URL)") \(text.count) 字符")
                if let fileURL { Diagnostics.probeRead(fileURL) }
            }
    }

    private var style: RenderStyle {
        RenderStyle(theme: theme, appearance: appearance, bodyFont: bodyFont, contentWidth: contentWidth)
    }

    /// 右键「重新载入」：重新读取磁盘上的文件并重新渲染
    private func reloadFromDisk() {
        guard let fileURL else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            text = MarkdownRenderer.decodeText(data)
            html = render(text, style: style)
            Diagnostics.log("重新载入文件：\(fileURL.lastPathComponent) \(data.count) 字节")
        } catch {
            Diagnostics.log("重新载入失败：\(Diagnostics.describe(error))")
        }
    }

    private func render(_ markdown: String, style: RenderStyle) -> String {
        let base = fileURL?.deletingLastPathComponent()
        var imageBytes = 0
        return MarkdownRenderer.renderDocument(markdown, title: fileURL?.lastPathComponent ?? "", style: style) { src in
            // 本地图片转成 data: URI 内嵌，避免 WebView 读取本地文件的权限问题
            guard let base, let url = MarkdownRenderer.localImageURL(src, relativeTo: base),
                  let data = try? Data(contentsOf: url),
                  imageBytes + data.count <= 32 * 1024 * 1024 else { return nil }
            imageBytes += data.count
            let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "image/png"
            return "data:\(mime);base64,\(data.base64EncodedString())"
        }
    }
}

// MARK: - 窗口尺寸记忆

/// 自己记录文档窗口的 frame。
///
/// 不能用 `NSWindow.setFrameAutosaveName`：同名 autosave 只能属于一个窗口，
/// 第二个文档窗口会设置失败，既拿不到保存的尺寸也不会再保存。
private struct WindowFrameMemory: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { FrameMemoryView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class FrameMemoryView: NSView {
    private static let key = "MarkWindowFrame"

    private var observers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, observers.isEmpty else { return }

        if let rect = Self.savedRect() {
            let screen = NSScreen.screens.first { $0.frame.intersects(rect) } ?? window.screen
            let target = screen.map { window.constrainFrameRect(rect, to: $0) } ?? rect
            window.setFrame(target, display: false)
        }

        let center = NotificationCenter.default
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification, NSWindow.willCloseNotification] {
            observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                guard let window else { return }
                Self.save(window.frame)
            })
        }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private static func savedRect() -> NSRect? {
        if let text = UserDefaults.standard.string(forKey: key) { return NSRectFromString(text) }
        // 兼容旧版本用 setFrameAutosaveName 存的格式："x y w h 屏幕原点 屏幕尺寸"
        if let legacy = UserDefaults.standard.string(forKey: "NSWindow Frame MarkDocumentWindow") {
            let numbers = legacy.split(separator: " ").compactMap { Double($0) }
            if numbers.count >= 4 {
                return NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
            }
        }
        return nil
    }

    private static func save(_ frame: NSRect) {
        guard frame.width >= 400, frame.height >= 300 else { return }
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: key)
    }
}

// MARK: - WebView

/// 持有当前窗口的 WebView，供菜单命令（打印、查找）使用
final class WebViewHolder: ObservableObject {
    weak var webView: WKWebView?

    /// 查找栏状态
    @Published var isSearching = false
    @Published var query = ""
    @Published var total = 0
    @Published var index = 0
    /// 每次打开查找时递增，用来重新选中输入框
    @Published var focusToken = 0
    /// 右键「重新载入」时递增，由 DocumentView 重新读取文件
    @Published var reloadToken = 0

    func beginFind() {
        isSearching = true
        focusToken += 1
    }

    func endFind() {
        isSearching = false
        total = 0
        index = 0
        webView?.evaluateJavaScript(FindInPage.clear, completionHandler: nil)
    }

    /// 查询词变化：重建高亮
    func search() {
        guard let webView else { return }
        guard !query.isEmpty else {
            total = 0
            index = 0
            webView.evaluateJavaScript(FindInPage.clear, completionHandler: nil)
            return
        }
        run(FindInPage.search(query, backwards: false), on: webView)
    }

    func next() { step(1) }
    func previous() { step(-1) }

    /// 页面重新加载（如切换配色）后恢复高亮
    func refind() {
        guard isSearching, !query.isEmpty, let webView else { return }
        run(FindInPage.search(query, backwards: false), on: webView)
    }

    private func step(_ direction: Int) {
        guard total > 0, let webView else { return }
        run(FindInPage.step(direction), on: webView)
    }

    private func run(_ script: String, on webView: WKWebView) {
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            guard let self, let dict = result as? [String: Any] else { return }
            let total = (dict["total"] as? NSNumber)?.intValue ?? 0
            let index = (dict["index"] as? NSNumber)?.intValue ?? 0
            DispatchQueue.main.async {
                self.total = total
                self.index = index
            }
        }
    }

    func print() {
        guard let webView, let window = webView.window else { return }
        let info = NSPrintInfo.shared
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        let operation = webView.printOperation(with: info)
        operation.view?.frame = webView.bounds
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }
}

private struct WebViewHolderKey: FocusedValueKey {
    typealias Value = WebViewHolder
}

extension FocusedValues {
    var webViewHolder: WebViewHolder? {
        get { self[WebViewHolderKey.self] }
        set { self[WebViewHolderKey.self] = newValue }
    }
}

struct MarkdownWebView: NSViewRepresentable {
    let html: String
    let zoom: Double
    var appearance: Appearance = .system
    var holder: WebViewHolder?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = true
        holder?.webView = webView
        context.coordinator.holder = holder
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.loadedHTML != html {
            let isReload = !coordinator.loadedHTML.isEmpty
            coordinator.loadedHTML = html
            if isReload {
                // 重新渲染（如切换配色）时保留滚动位置
                webView.evaluateJavaScript("window.scrollY") { y, _ in
                    coordinator.restoreScrollY = y as? Double
                    webView.loadHTMLString(html, baseURL: nil)
                }
            } else {
                webView.loadHTMLString(html, baseURL: nil)
            }
        }
        if webView.pageZoom != zoom { webView.pageZoom = zoom }
        // 强制浅色 / 深色时，滚动条等原生控件也跟着切换
        let name: NSAppearance.Name? = appearance == .light ? .aqua : appearance == .dark ? .darkAqua : nil
        if webView.appearance?.name != name { webView.appearance = name.map { NSAppearance(named: $0)! } }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML = ""
        var restoreScrollY: Double?
        weak var holder: WebViewHolder?
        private var lastReloadAt = Date.distantPast

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            holder?.refind()
            guard let y = restoreScrollY else { return }
            restoreScrollY = nil
            webView.evaluateJavaScript("window.scrollTo(0, \(y))")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            Diagnostics.log("WebView 载入失败：\(Diagnostics.describe(error))")
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            Diagnostics.log("WebView 载入中断：\(Diagnostics.describe(error))")
        }

        /// 页内锚点（脚注）在 WebView 内跳转，其余链接交给系统默认 App
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // 页面是用 loadHTMLString 载入的，WebKit 自带的「重新载入」会跳到 about:blank 变白屏，
            // 这里拦下来，改用现有 HTML 重新载入
            if action.navigationType == .reload {
                decisionHandler(.cancel)
                // WebKit 对同一次重新载入会连发几次（取消后重试），只处理第一次
                let now = Date()
                guard now.timeIntervalSince(lastReloadAt) > 0.5 else { return }
                lastReloadAt = now
                if let holder {
                    holder.reloadToken += 1
                } else {
                    reloadLoadedHTML(webView)
                }
                return
            }
            guard action.navigationType == .linkActivated, let url = action.request.url,
                  url.scheme != "about" else {
                decisionHandler(.allow)
                return
            }
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
        }

        /// 没有文件路径时的兜底：重新载入当前内存中的 HTML，保留滚动位置
        private func reloadLoadedHTML(_ webView: WKWebView) {
            let html = loadedHTML
            webView.evaluateJavaScript("window.scrollY") { y, _ in
                self.restoreScrollY = y as? Double
                webView.loadHTMLString(html, baseURL: nil)
            }
        }
    }
}
