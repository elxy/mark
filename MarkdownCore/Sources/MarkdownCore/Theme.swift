import Foundation

// MARK: - 渲染样式

/// 配色方案
public enum Theme: String, CaseIterable, Identifiable, Sendable {
    case system, github, solarized, nord, sepia, terminal, obsidian, minimal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "系统"
        case .github: "GitHub"
        case .solarized: "Solarized"
        case .nord: "Nord"
        case .sepia: "纸墨"
        case .terminal: "终端"
        case .obsidian: "Obsidian"
        case .minimal: "Minimal"
        }
    }

    var light: Palette {
        switch self {
        case .system: .systemLight
        case .github: .githubLight
        case .solarized: .solarizedLight
        case .nord: .nordLight
        case .sepia: .sepiaLight
        case .terminal: .terminalLight
        case .obsidian: .obsidianLight
        case .minimal: .minimalLight
        }
    }

    var dark: Palette {
        switch self {
        case .system: .systemDark
        case .github: .githubDark
        case .solarized: .solarizedDark
        case .nord: .nordDark
        case .sepia: .sepiaDark
        case .terminal: .terminalDark
        case .obsidian: .obsidianDark
        case .minimal: .minimalDark
        }
    }

    /// 正文字体（纸墨用衬线体）
    var bodyFont: String {
        switch self {
        case .sepia: fontSerif
        default: fontSans
        }
    }
}

// 字体栈
let fontSans = #"-apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif"#
let fontSerif = #"ui-serif, "New York", "Songti SC", serif"#
let fontRounded = #"ui-rounded, "SF Pro Rounded", "PingFang SC", sans-serif"#
let fontMono = #""Sarasa Fixed SC", ui-monospace, "SF Mono", Menlo, Consolas, monospace"#
let fontCode = #"ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace"#

/// 正文字体：跟随配色，或显式指定
public enum BodyFont: String, CaseIterable, Identifiable, Sendable {
    case theme, sans, serif, rounded, mono

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .theme: "跟随配色"
        case .sans: "黑体"
        case .serif: "衬线"
        case .rounded: "圆体"
        case .mono: "等宽"
        }
    }

    /// 解析成 CSS font-family；`.theme` 用配色自带的正文
    func family(for theme: Theme) -> String {
        switch self {
        case .theme: theme.bodyFont
        case .sans: fontSans
        case .serif: fontSerif
        case .rounded: fontRounded
        case .mono: fontMono
        }
    }
}

/// 外观：跟随系统 / 始终浅色 / 始终深色
public enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    /// <meta name="color-scheme"> / CSS color-scheme 的取值
    var colorScheme: String {
        switch self {
        case .system: "light dark"
        case .light: "light"
        case .dark: "dark"
        }
    }
}

public struct RenderStyle: Equatable, Sendable {
    public var theme: Theme
    public var appearance: Appearance
    /// 正文字体，`.theme` 表示用配色自带的字体
    public var bodyFont: BodyFont
    /// 正文最大宽度，占窗口宽度的百分比（40...100）
    public var contentWidth: Int

    public init(theme: Theme = .system, appearance: Appearance = .system,
                bodyFont: BodyFont = .theme,
                contentWidth: Int = RenderSettings.defaultContentWidth) {
        self.theme = theme
        self.appearance = appearance
        self.bodyFont = bodyFont
        self.contentWidth = RenderSettings.clamp(contentWidth)
    }
}

// MARK: - App 与 Quick Look 扩展共享的设置

public enum RenderSettings {
    /// App Group：App 与扩展都在沙盒中，通过同一个 suite 共享设置
    public static let suiteName = "N33765P84K.com.markdownext.Mark"
    public static let themeKey = "theme"
    public static let appearanceKey = "appearance"
    public static let fontKey = "bodyFont"
    public static let contentWidthKey = "contentWidth"

    public static let defaultContentWidth = 75

    public static var defaults: UserDefaults { UserDefaults(suiteName: suiteName) ?? .standard }

    public static func clamp(_ percent: Int) -> Int { min(100, max(40, percent)) }

    public static func load() -> RenderStyle {
        let d = defaults
        // integer(forKey:) 在缺省时返回 0，用 object 区分「未设置」
        let width = (d.object(forKey: contentWidthKey) as? Int) ?? defaultContentWidth
        return RenderStyle(theme: d.string(forKey: themeKey).flatMap(Theme.init) ?? .system,
                           appearance: d.string(forKey: appearanceKey).flatMap(Appearance.init) ?? .system,
                           bodyFont: d.string(forKey: fontKey).flatMap(BodyFont.init) ?? .theme,
                           contentWidth: width)
    }
}

// MARK: - 调色板

struct Palette {
    var fg, fgMuted, bg, separator, link, fill, codeBg, rowAlt, mark, error: String
    var kw, type, str, num, com, lit, fn, meta, pre, variable, tag, attr, builtin: String
    var addFg, addBg, delFg, delBg: String

    var cssVariables: String {
        """
        --fg: \(fg); --fg-muted: \(fgMuted); --bg: \(bg); --separator: \(separator); --link: \(link);
        --fill: \(fill); --code-bg: \(codeBg); --row-alt: \(rowAlt); --mark: \(mark); --error: \(error);
        --hl-kw: \(kw); --hl-type: \(type); --hl-str: \(str); --hl-num: \(num); --hl-com: \(com);
        --hl-lit: \(lit); --hl-fn: \(fn); --hl-meta: \(meta); --hl-pre: \(pre); --hl-var: \(variable);
        --hl-tag: \(tag); --hl-attr: \(attr); --hl-bi: \(builtin);
        --hl-add-fg: \(addFg); --hl-add-bg: \(addBg); --hl-del-fg: \(delFg); --hl-del-bg: \(delBg);
        """
    }
}

extension Palette {
    // 系统：macOS 语义色 + Xcode「Default (Light/Dark)」代码配色
    static let systemLight = Palette(
        fg: "-apple-system-label", fgMuted: "-apple-system-secondary-label", bg: "-apple-system-text-background",
        separator: "-apple-system-separator", link: "-apple-system-blue", fill: "rgba(0, 0, 0, .04)",
        codeBg: "rgba(0, 0, 0, .06)", rowAlt: "-apple-system-odd-alternating-content-background",
        mark: "-apple-system-find-highlight-background", error: "-apple-system-red",
        kw: "#9b2393", type: "#3900a0", str: "#c41a16", num: "#1c00cf", com: "#5d6c79", lit: "#9b2393",
        fn: "#6c36a9", meta: "#815f03", pre: "#643820", variable: "#326d74", tag: "#0b4f79", attr: "#0f68a0",
        builtin: "#6c36a9", addFg: "-apple-system-green", addBg: "rgba(52, 199, 89, .12)",
        delFg: "-apple-system-red", delBg: "rgba(255, 56, 60, .1)")

    static let systemDark: Palette = {
        var p = systemLight
        p.fill = "rgba(255, 255, 255, .05)"; p.codeBg = "rgba(255, 255, 255, .1)"; p.mark = "rgba(255, 214, 10, .35)"
        p.kw = "#fc5fa3"; p.type = "#d0a8ff"; p.str = "#fc6a5d"; p.num = "#d0bf69"; p.com = "#6c7986"; p.lit = "#fc5fa3"
        p.fn = "#a167e6"; p.meta = "#bf8555"; p.pre = "#fd8f3f"; p.variable = "#67b7a4"; p.tag = "#5dd8ff"
        p.attr = "#41a1c0"; p.builtin = "#a167e6"
        p.addBg = "rgba(48, 209, 88, .16)"; p.delBg = "rgba(255, 69, 58, .16)"
        return p
    }()

    // GitHub（Primer 配色）
    static let githubLight = Palette(
        fg: "#1f2328", fgMuted: "#59636e", bg: "#ffffff", separator: "#d1d9e0", link: "#0969da",
        fill: "#f6f8fa", codeBg: "#818b981f", rowAlt: "#f6f8fa", mark: "#fff8c5", error: "#d1242f",
        kw: "#cf222e", type: "#953800", str: "#0a3069", num: "#0550ae", com: "#59636e", lit: "#0550ae",
        fn: "#8250df", meta: "#8250df", pre: "#cf222e", variable: "#953800", tag: "#116329", attr: "#0550ae",
        builtin: "#0550ae", addFg: "#116329", addBg: "#dafbe1", delFg: "#82071e", delBg: "#ffebe9")

    static let githubDark = Palette(
        fg: "#f0f6fc", fgMuted: "#9198a1", bg: "#0d1117", separator: "#3d444d", link: "#4493f8",
        fill: "#151b23", codeBg: "#656c7633", rowAlt: "#151b23", mark: "#bb800926", error: "#f85149",
        kw: "#ff7b72", type: "#ffa657", str: "#a5d6ff", num: "#79c0ff", com: "#9198a1", lit: "#79c0ff",
        fn: "#d2a8ff", meta: "#d2a8ff", pre: "#ff7b72", variable: "#ffa657", tag: "#7ee787", attr: "#79c0ff",
        builtin: "#79c0ff", addFg: "#aff5b4", addBg: "#033a16", delFg: "#ffdcd7", delBg: "#67060c")

    // Solarized（Ethan Schoonover 的 16 色）
    static let solarizedLight = Palette(
        fg: "#657b83", fgMuted: "#93a1a1", bg: "#fdf6e3", separator: "#e2dbc6", link: "#268bd2",
        fill: "#eee8d5", codeBg: "#eee8d5", rowAlt: "#f6efdb", mark: "#f3e2a5", error: "#dc322f",
        kw: "#859900", type: "#b58900", str: "#2aa198", num: "#d33682", com: "#93a1a1", lit: "#cb4b16",
        fn: "#268bd2", meta: "#6c71c4", pre: "#cb4b16", variable: "#268bd2", tag: "#268bd2", attr: "#b58900",
        builtin: "#6c71c4", addFg: "#859900", addBg: "rgba(133, 153, 0, .12)", delFg: "#dc322f",
        delBg: "rgba(220, 50, 47, .1)")

    static let solarizedDark: Palette = {
        var p = solarizedLight
        p.fg = "#839496"; p.fgMuted = "#586e75"; p.bg = "#002b36"; p.separator = "#164452"
        p.fill = "#073642"; p.codeBg = "#073642"; p.rowAlt = "#04313c"; p.mark = "rgba(181, 137, 0, .35)"
        p.com = "#586e75"
        return p
    }()

    // 终端：对齐本机 WezTerm 配色（浅色 Solarized (light) (terminal.sexy)，深色 Google Dark (Gogh)）
    // 深色语法色取自 Google 调色板的浅色档，保证 #202124 背景上的可读性
    static var terminalLight: Palette {
        var p = solarizedLight
        p.fg = "#586e75"
        return p
    }

    static let terminalDark = Palette(
        fg: "#e8eaed", fgMuted: "#9aa0a6", bg: "#202124", separator: "#3c4043", link: "#8ab4f8",
        fill: "#292a2d", codeBg: "#2f3134", rowAlt: "#26272b", mark: "rgba(251, 188, 4, .3)", error: "#f28b82",
        kw: "#c58af9", type: "#fdd663", str: "#81c995", num: "#fcad70", com: "#9aa0a6", lit: "#24c1e0",
        fn: "#8ab4f8", meta: "#24c1e0", pre: "#f28b82", variable: "#e8eaed", tag: "#f28b82", attr: "#fdd663",
        builtin: "#c58af9", addFg: "#81c995", addBg: "rgba(52, 168, 83, .16)", delFg: "#f28b82",
        delBg: "rgba(234, 67, 53, .16)")

    // Obsidian 默认主题：base 色阶 + accent 紫，代码色取自主题的 --code-* 变量
    static let obsidianLight = Palette(
        fg: "#222222", fgMuted: "#5c5c5c", bg: "#ffffff", separator: "#e4e4e4", link: "#8a5cf5",
        fill: "#fafafa", codeBg: "#f6f6f6", rowAlt: "#ffffff", mark: "rgba(224, 172, 0, .3)", error: "#e93147",
        kw: "#d53984", type: "#00bfbc", str: "#08b94e", num: "#7852ee", com: "#ababab", lit: "#ec7500",
        fn: "#e0ac00", meta: "#ababab", pre: "#e93147", variable: "#00bfbc", tag: "#e93147", attr: "#00bfbc",
        builtin: "#7852ee", addFg: "#08b94e", addBg: "rgba(8, 185, 78, .12)", delFg: "#e93147",
        delBg: "rgba(233, 49, 71, .1)")

    static let obsidianDark = Palette(
        fg: "#dadada", fgMuted: "#b3b3b3", bg: "#1c1c1c", separator: "#333333", link: "#8a5cf5",
        fill: "#232323", codeBg: "#282828", rowAlt: "#1c1c1c", mark: "rgba(224, 222, 113, .3)", error: "#fb464c",
        kw: "#fa99cd", type: "#53dfdd", str: "#44cf6e", num: "#a882ff", com: "#666666", lit: "#e9973f",
        fn: "#e0de71", meta: "#666666", pre: "#fb464c", variable: "#53dfdd", tag: "#fb464c", attr: "#53dfdd",
        builtin: "#a882ff", addFg: "#44cf6e", addBg: "rgba(68, 207, 110, .14)", delFg: "#fb464c",
        delBg: "rgba(251, 70, 76, .14)")

    // Minimal（@kepano）：中性灰 base + 低饱和蓝 accent；语法色沿 Obsidian 默认（Minimal 不覆盖 --code-*）
    static let minimalLight = Palette(
        fg: "#0f0f0f", fgMuted: "#757575", bg: "#ffffff", separator: "#e6e6e6", link: "#6a8695",
        fill: "#f5f5f5", codeBg: "#f5f5f5", rowAlt: "#ffffff", mark: "rgba(255, 225, 0, .5)", error: "#e93147",
        kw: "#d53984", type: "#00bfbc", str: "#08b94e", num: "#7852ee", com: "#b5b5b5", lit: "#ec7500",
        fn: "#e0ac00", meta: "#b5b5b5", pre: "#e93147", variable: "#00bfbc", tag: "#e93147", attr: "#00bfbc",
        builtin: "#7852ee", addFg: "#08b94e", addBg: "rgba(8, 185, 78, .12)", delFg: "#e93147",
        delBg: "rgba(233, 49, 71, .1)")

    static let minimalDark = Palette(
        fg: "#d1d1d1", fgMuted: "#999999", bg: "#262626", separator: "#363636", link: "#889eaa",
        fill: "#212121", codeBg: "#212121", rowAlt: "#262626", mark: "rgba(255, 177, 80, .3)", error: "#fb464c",
        kw: "#fa99cd", type: "#53dfdd", str: "#44cf6e", num: "#a882ff", com: "#595959", lit: "#e9973f",
        fn: "#e0de71", meta: "#595959", pre: "#fb464c", variable: "#53dfdd", tag: "#fb464c", attr: "#53dfdd",
        builtin: "#a882ff", addFg: "#44cf6e", addBg: "rgba(68, 207, 110, .14)", delFg: "#fb464c",
        delBg: "rgba(251, 70, 76, .14)")

    // Nord（Arctic Ice Studio）
    static let nordLight = Palette(
        fg: "#2e3440", fgMuted: "#4c566a", bg: "#eceff4", separator: "#d8dee9", link: "#5e81ac",
        fill: "#e5e9f0", codeBg: "#d8dee9", rowAlt: "#e5e9f0", mark: "rgba(235, 203, 139, .5)", error: "#bf616a",
        kw: "#5e81ac", type: "#3f8c8a", str: "#5c7f3e", num: "#a0708f", com: "#7b88a1", lit: "#5e81ac",
        fn: "#2e7a96", meta: "#c0704a", pre: "#5e81ac", variable: "#2e3440", tag: "#5e81ac", attr: "#3f8c8a",
        builtin: "#2e7a96", addFg: "#5c7f3e", addBg: "rgba(163, 190, 140, .25)", delFg: "#bf616a",
        delBg: "rgba(191, 97, 106, .15)")

    static let nordDark = Palette(
        fg: "#d8dee9", fgMuted: "#9aa5ba", bg: "#2e3440", separator: "#434c5e", link: "#88c0d0",
        fill: "#3b4252", codeBg: "#3b4252", rowAlt: "#353c4a", mark: "rgba(235, 203, 139, .3)", error: "#bf616a",
        kw: "#81a1c1", type: "#8fbcbb", str: "#a3be8c", num: "#b48ead", com: "#616e88", lit: "#81a1c1",
        fn: "#88c0d0", meta: "#d08770", pre: "#5e81ac", variable: "#d8dee9", tag: "#81a1c1", attr: "#8fbcbb",
        builtin: "#88c0d0", addFg: "#a3be8c", addBg: "rgba(163, 190, 140, .15)", delFg: "#bf616a",
        delBg: "rgba(191, 97, 106, .18)")

    // 纸墨：暖色纸张 + 衬线正文
    static let sepiaLight = Palette(
        fg: "#3b3125", fgMuted: "#7a6a55", bg: "#f8f1e3", separator: "#e3d7c1", link: "#9a4d1f",
        fill: "#f1e7d4", codeBg: "#ecdfc7", rowAlt: "#f3ead9", mark: "#f6dd9a", error: "#b3261e",
        kw: "#8b3a2b", type: "#7a5a1c", str: "#4f6b2b", num: "#9b4f0f", com: "#9a8a72", lit: "#8b3a2b",
        fn: "#5b4a8a", meta: "#8a6a2a", pre: "#8b3a2b", variable: "#3f6b73", tag: "#8b3a2b", attr: "#7a5a1c",
        builtin: "#5b4a8a", addFg: "#4f6b2b", addBg: "#e6efd2", delFg: "#a23a2a", delBg: "#f6ddd5")

    static let sepiaDark = Palette(
        fg: "#e6dccb", fgMuted: "#a3967f", bg: "#221d17", separator: "#3a3229", link: "#e0a26b",
        fill: "#2b251e", codeBg: "#332c23", rowAlt: "#28221b", mark: "rgba(214, 170, 80, .35)", error: "#f08070",
        kw: "#e88a6e", type: "#e0b56b", str: "#b5c98a", num: "#e6a25c", com: "#85786a", lit: "#e88a6e",
        fn: "#b9a6e8", meta: "#d4b06a", pre: "#e88a6e", variable: "#8ec1c9", tag: "#e88a6e", attr: "#e0b56b",
        builtin: "#b9a6e8", addFg: "#b5c98a", addBg: "rgba(181, 201, 138, .14)", delFg: "#f08070",
        delBg: "rgba(240, 128, 112, .14)")
}
