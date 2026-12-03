# Mark

极简的 macOS Markdown 阅读器 + Finder 快速查看（空格预览）扩展。纯原生实现，不打包任何 JS 库。

- **空格预览**：在 Finder 中选中 `.md` 按空格即可预览
- **双击阅读**：独立的极简阅读窗口，支持缩放（⌘+ / ⌘- / ⌘0）、打印、共享；右键「重新载入」会重读磁盘上的文件
- **用其他应用打开**：工具栏按钮一键用上次用过的应用打开当前文件（首次点击时选择）；点右侧箭头列出 6 个应用——最近用过的在前，其余按系统顺序——选中即生效并记住，更多应用收在「其他应用」子菜单里
- **窗口尺寸记忆**：自己记录文档窗口的 frame（大小与位置），调整/关窗时保存，新开窗口与下次启动沿用（同名 `setFrameAutosaveName` 只能属于一个窗口，多窗口会失效）
- **页内搜索**：⌘F 打开查找栏，回车下一个、⇧⌘G 上一个、Esc 关闭；高亮全部命中并显示 `3/12`，切换配色后自动重新高亮
- **GFM**：表格、任务列表、删除线、自动链接、脚注、YAML front matter
- **LaTeX 公式**：`$...$`、`$$...$$`、`\(...\)`、`\[...\]`、` ```math `，转换成 MathML 交给系统 WebKit 原生排版
- **代码高亮**：40 多种语言，自研的轻量词法高亮
- **配色方案**：系统 / GitHub / Solarized / Nord / 纸墨 / 终端 / Obsidian / Minimal，可选跟随系统、浅色、深色；阅读器与空格预览共用设置（⌘,）
  - 「Obsidian」取自 Obsidian 默认主题的 base 色阶与 accent 紫（`hsl(258, 88%, 66%)`），代码色沿用其 `--code-*` 变量
  - 「Minimal」取自本机 `~/.obsidian/themes/Minimal`：`--bg1/bg2`、`--ui1`、`--tx1..4`、`--ax1`（低饱和蓝），按 base-l 96%（浅）/ 15%（深）现算；语法色沿用 Obsidian 默认，因为 Minimal 不覆盖 `--code-*`
  - 「终端」对齐本机 WezTerm：浅色用 Solarized (light) (terminal.sexy)，深色用 Google Dark (Gogh)，深色语法色取 Google 调色板的浅色档以保证 `#202124` 背景上的可读性
- **正文宽度**：可调正文占窗口宽度的比例（40%–100%，默认 75%），替代原先固定的 820px 最大宽度
- **正文字体**：跟随配色（纸墨用衬线，其余黑体）/ 黑体 / 衬线 / 圆体 / 等宽（Sarasa Fixed SC，未安装时回落到系统等宽）；标题继承正文字体；选「等宽」时代码块也用同一字体，公式不受影响
- **本地图片**：支持相对路径引用的图片

## 实现

| 部分 | 方案 |
|---|---|
| Markdown 解析 | [cmark-gfm](https://github.com/apple/swift-cmark)（Apple 维护的 gfm 分支） |
| LaTeX | 自研 LaTeX → MathML 转换器（`MarkdownCore/Sources/MarkdownCore/Math`） |
| 代码高亮 | 自研按字节扫描的高亮器（`MarkdownCore/Sources/MarkdownCore/Highlight`） |
| 预览扩展 | Quick Look data-based preview，输出静态 HTML |
| 阅读器 | SwiftUI `DocumentGroup` + `WKWebView` |

## 构建

需要 Xcode 26+ 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
brew install xcodegen
./build.sh          # 构建、签名并安装到 /Applications/Mark.app，同时注册 Quick Look 扩展
```

本仓库当前用 Apple Development 证书（团队 `N33765P84K`）做本机自用签名。换成别的开发者账号时，需要把以下位置的团队 ID 一起改掉：

- `project.yml`
- `App/App.entitlements`、`QuickLook/QuickLook.entitlements`（App Group）
- `MarkdownCore/Sources/MarkdownCore/Theme.swift`（`RenderSettings.suiteName`）

若机器上还装了 Obsidian 等也声明 `net.daringfireball.markdown` 的 Quick Look 扩展，系统可能选中它而不是 Mark。改一次用户选举即可（可回退为 `use`）：

```bash
pluginkit -e ignore -i md.obsidian.quicklook
```

把 Mark 设为 `.md` 的默认打开方式（需要先 `brew install duti`）：

```bash
duti -s com.markdownext.Mark net.daringfireball.markdown all
```

渲染核心可以单独用命令行调试：

```bash
cd MarkdownCore
swift build -c release
.build/release/mdrender ../Samples/demo.md out.html [system|github|solarized|nord|sepia|terminal|obsidian|minimal] [system|light|dark] [40-100] [theme|sans|serif|rounded|mono]
```

## 目录

```
App/            阅读器（SwiftUI）
QuickLook/      Quick Look 预览扩展
MarkdownCore/   渲染核心（Swift Package）：Markdown → HTML、LaTeX → MathML、代码高亮、配色
Tools/          图标源文件（icon.svg）与生成脚本
Samples/        示例文档
```

## 许可

MIT

## 图标

工具栏图标取自 [Lucide](https://lucide.dev)（ISC 许可），SVG 资源在 `App/Assets.xcassets`。
