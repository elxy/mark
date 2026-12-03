import AppKit
import Foundation
import os

/// 排查「未能打开文稿」用的诊断日志。
///
/// 同时写两处：统一日志（`subsystem=com.markdownext.Mark`，可用「控制台」查看）
/// 和沙盒容器内的文本文件，后者可以直接 tail。超过 256KB 时重写。
enum Diagnostics {
    static let logURL: URL = {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mark.log")
    }()

    private static let osLogger = Logger(subsystem: "com.markdownext.Mark", category: "diagnostics")
    private static let serial = DispatchQueue(label: "com.markdownext.Mark.diagnostics")
    private static let maxBytes = 256 * 1024
    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    static func log(_ message: String) {
        osLogger.log("\(message, privacy: .public)")
        let line = Data("\(stamp.string(from: Date())) \(message)\n".utf8)
        serial.async {
            if let size = try? FileManager.default.attributesOfItem(atPath: logURL.path)[.size] as? Int,
               size > maxBytes {
                try? FileManager.default.removeItem(at: logURL)
            }
            if let handle = try? FileHandle(forWritingTo: logURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
            } else {
                try? line.write(to: logURL)
            }
        }
    }

    /// 把错误拆成 domain / code / 描述 / 底层错误，便于定位是权限、文件协调还是格式问题。
    static func describe(_ error: Error, depth: Int = 0) -> String {
        let ns = error as NSError
        var parts = ["domain=\(ns.domain)", "code=\(ns.code)", "desc=\(ns.localizedDescription)"]
        if let reason = ns.localizedFailureReason { parts.append("reason=\(reason)") }
        if let suggestion = ns.localizedRecoverySuggestion { parts.append("suggestion=\(suggestion)") }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError, depth < 4 {
            parts.append("underlying(domain=\(underlying.domain) code=\(underlying.code) desc=\(underlying.localizedDescription))")
        }
        let known: Set<String> = [NSUnderlyingErrorKey, NSLocalizedDescriptionKey,
                                  NSLocalizedFailureReasonErrorKey, NSLocalizedRecoverySuggestionErrorKey,
                                  NSLocalizedFailureErrorKey, NSHelpAnchorErrorKey]
        let extra = ns.userInfo.filter { !known.contains($0.key) }
        if !extra.isEmpty { parts.append("userInfo=\(extra)") }
        return parts.joined(separator: " ")
    }

    /// 用 FileWrapper 之外的方式再读一次，判断是「文件读不到」还是「读到了但解析不了」。
    /// 只在拿到文件路径时可用，失败时把底层错误一并写进日志。
    static func probeRead(_ url: URL) {
        do {
            let data = try Data(contentsOf: url)
            log("直接读取成功：\(url.path) \(data.count) 字节")
        } catch {
            log("直接读取失败：\(url.path) \(describe(error))")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let args = ProcessInfo.processInfo.arguments.dropFirst().joined(separator: " ")
        Diagnostics.log("启动 v\(version) 参数=[\(args)] 沙盒=\(ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] ?? "无")")
        Diagnostics.log("日志文件：\(Diagnostics.logURL.path)")
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        for window in NSApp.windows where window.isVisible {
            let url = window.representedURL?.path ?? "nil"
            Diagnostics.log("可见窗口：\(type(of: window)) 标题=「\(window.title)」 representedURL=\(url)")
        }
    }
}

enum LogCommands {
    /// 帮助菜单里的入口，省得用户去翻沙盒路径
    static func open() {
        NSWorkspace.shared.open(Diagnostics.logURL)
    }
}
