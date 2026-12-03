import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 工具栏「用其他应用打开」：
/// - 点击主按钮：用最近选择过的应用打开；还没有记录时弹出应用选择面板
/// - 点击菜单：按「最近选择过的在前、其余按系统推荐顺序」列出 6 个应用，其余收进「其他应用」子菜单
struct OpenWithControl: View {
    let fileURL: URL

    /// 用过的应用，JSON 数组，顺序即最近使用时间倒序，第一条是点主按钮时用的应用
    @AppStorage(OpenWithControl.recentKey) private var recentRaw = ""

    static let recentKey = "openWithRecentApplications"
    /// 菜单里直接列出的应用数量
    static let menuCount = 6
    /// 使用记录保留条数，够排序用即可
    static let maxRemembered = 12
    /// 旧版本只存了一个路径，读的时候兼容一下
    private static let legacyKey = "openWithDefaultApplication"

    /// 记住的应用：bundle id 用来在应用被移动或升级后重新找到它
    struct RememberedApp: Codable, Hashable {
        var bundleID: String
        var path: String
    }

    var body: some View {
        let shown = menuApplications
        let others = candidateApplications.filter { app in !shown.contains { sameApp($0, app) } }

        Menu {
            ForEach(shown, id: \.self) { app in
                appButton(app)
            }
            if !others.isEmpty {
                Menu("其他应用") {
                    ForEach(others, id: \.self) { app in
                        appButton(app)
                    }
                }
            }
            Divider()
            Button("选择应用…") { pickApplication() }
        } label: {
            Label("用其他应用打开", image: "ToolbarOpenWith")
        } primaryAction: {
            openWithRemembered()
        }
        .help(helpText)
    }

    private var helpText: String {
        if let app = recentApps.first {
            return "用「\(name(of: app))」打开"
        }
        return "用其他应用打开（尚未选择，点击选择）"
    }

    // MARK: - 记住的应用

    private var recentApps: [URL] {
        let remembered = rememberedApps.compactMap(resolve)
        if !remembered.isEmpty { return remembered }
        // 旧版本用 openWithDefaultApplication 存过单个路径
        if let legacy = UserDefaults.standard.string(forKey: Self.legacyKey), !legacy.isEmpty,
           FileManager.default.fileExists(atPath: legacy) {
            return [URL(fileURLWithPath: legacy)]
        }
        return []
    }

    /// 菜单里列出的应用：最近选择过的在前，其余按系统推荐顺序补齐
    private var menuApplications: [URL] {
        let recent = recentApps
        let rest = candidateApplications.filter { app in !recent.contains { sameApp($0, app) } }
        return Array((recent + rest).prefix(Self.menuCount))
    }

    private var rememberedApps: [RememberedApp] {
        guard let data = recentRaw.data(using: .utf8),
              let list = try? JSONDecoder().decode([RememberedApp].self, from: data) else { return [] }
        return list
    }

    /// 路径失效时按 bundle id 找回被移动/升级的应用
    private func resolve(_ app: RememberedApp) -> URL? {
        if FileManager.default.fileExists(atPath: app.path) { return URL(fileURLWithPath: app.path) }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
    }

    private func remember(_ app: URL) {
        let id = bundleID(of: app)
        var list = rememberedApps.filter { $0.bundleID != id }
        list.insert(RememberedApp(bundleID: id, path: app.path), at: 0)
        if let data = try? JSONEncoder().encode(Array(list.prefix(Self.maxRemembered))) {
            recentRaw = String(decoding: data, as: UTF8.self)
        }
    }

    // MARK: - 应用清单

    /// 系统推荐的 App：去掉自己（Mark 已在用），并按 bundle id 去重（本机可能装了多份）
    private var candidateApplications: [URL] {
        let selfBundleID = Bundle.main.bundleIdentifier
        var seen = Set<String>()
        var result: [URL] = []
        for app in NSWorkspace.shared.urlsForApplications(toOpen: fileURL) where app.pathExtension == "app" {
            let key = bundleID(of: app)
            guard key != selfBundleID, seen.insert(key).inserted else { continue }
            result.append(app)
        }
        return result
    }

    private func bundleID(of app: URL) -> String {
        Bundle(url: app)?.bundleIdentifier ?? app.path
    }

    private func sameApp(_ a: URL, _ b: URL) -> Bool {
        bundleID(of: a) == bundleID(of: b)
    }

    private func name(of app: URL) -> String {
        let bundle = Bundle(url: app)
        return bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? app.deletingPathExtension().lastPathComponent
    }

    private func appButton(_ app: URL) -> some View {
        Button {
            use(app)
        } label: {
            Label {
                Text(name(of: app))
            } icon: {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
            }
            // macOS 26/27 默认在菜单里隐藏图标，显式要求同时显示标题与图标
            .labelStyle(.titleAndIcon)
        }
    }

    // MARK: - 打开

    private func use(_ app: URL) {
        remember(app)
        open(with: app)
    }

    private func openWithRemembered() {
        guard let app = recentApps.first else {
            pickApplication()
            return
        }
        use(app)
    }

    private func open(with app: URL) {
        let scoped = app.startAccessingSecurityScopedResource()
        NSWorkspace.shared.open([fileURL], withApplicationAt: app,
                                configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if scoped { app.stopAccessingSecurityScopedResource() }
            if let error {
                Diagnostics.log("用「\(app.lastPathComponent)」打开失败：\(Diagnostics.describe(error))")
            } else {
                Diagnostics.log("用「\(app.lastPathComponent)」打开：\(fileURL.lastPathComponent)")
            }
        }
    }

    private func pickApplication() {
        let panel = NSOpenPanel()
        panel.message = "选择用来打开 Markdown 的应用"
        panel.prompt = "选择"
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let app = panel.url else { return }
        use(app)
    }
}
