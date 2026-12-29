import AppKit
import Darwin
import Foundation

/// The kinds of software containers TrustDrop accepts.
enum SoftwareKind: String, CaseIterable {
    case app
    case dmg
    case pkg
    case mpkg

    init?(url: URL) {
        let ext = url.pathExtension.lowercased()
        guard let kind = SoftwareKind(rawValue: ext) else { return nil }
        self = kind
    }

    var isBundle: Bool { self == .app }

    var displayName: String {
        switch self {
        case .app: return "应用"
        case .dmg: return "磁盘映像"
        case .pkg, .mpkg: return "安装包"
        }
    }
}

/// The result of clearing quarantine from one dropped item.
struct TrustReport {
    let url: URL
    let kind: SoftwareKind?
    let visitedCount: Int
    let removedCount: Int
    let failureCount: Int
    let opened: Bool
    let errorMessage: String?
    let failedExample: String?

    var succeeded: Bool { errorMessage == nil }
    /// Quarantine was cleared, but Launch Services could not open the software.
    var clearedButNotOpened: Bool {
        failureCount == 0 && visitedCount > 0 && !opened && errorMessage != nil
    }
    var name: String { url.lastPathComponent }

    static func failure(url: URL, kind: SoftwareKind? = nil, message: String) -> TrustReport {
        TrustReport(
            url: url,
            kind: kind,
            visitedCount: 0,
            removedCount: 0,
            failureCount: 0,
            opened: false,
            errorMessage: message,
            failedExample: nil
        )
    }
}

/// Clears the Gatekeeper quarantine attribute from software the user explicitly drops in,
/// then asks Launch Services to open it. It never changes system security settings.
struct TrustService {
    static let quarantineAttribute = "com.apple.quarantine"
    typealias Launcher = (URL) -> Bool

    private struct ItemInfo {
        let isDirectory: Bool
        let isRegularFile: Bool
        let isSymbolicLink: Bool
    }

    private struct CleanStats {
        var visitedCount = 0
        var removedCount = 0
        var failureCount = 0
        var failedExample: String?

        mutating func recordFailure(_ url: URL) {
            failureCount += 1
            if failedExample == nil { failedExample = url.path }
        }
    }

    private enum RemovalResult {
        case removed
        case absent
        case failed
    }

    func process(
        _ urls: [URL],
        openAfterClearing: Bool = true,
        launcher: Launcher? = nil
    ) -> [TrustReport] {
        urls.map { process($0, openAfterClearing: openAfterClearing, launcher: launcher) }
    }

    func process(
        _ url: URL,
        openAfterClearing: Bool = true,
        launcher: Launcher? = nil
    ) -> TrustReport {
        guard let kind = SoftwareKind(url: url) else {
            return .failure(url: url, message: "仅支持 .app、.dmg、.pkg 和 .mpkg 文件。")
        }
        guard let info = Self.itemInfo(at: url) else {
            return .failure(url: url, kind: kind, message: "找不到文件，可能已被移动或删除。")
        }
        if info.isSymbolicLink {
            return .failure(url: url, kind: kind, message: "不支持符号链接，请拖入原始文件。")
        }
        if kind == .app {
            guard info.isDirectory else {
                return .failure(url: url, kind: kind, message: "这不是有效的 .app 应用包。")
            }
            let infoPlist = url.appendingPathComponent("Contents/Info.plist")
            guard let plistInfo = Self.itemInfo(at: infoPlist), plistInfo.isRegularFile else {
                return .failure(url: url, kind: kind, message: "这不是有效的 .app 应用包，缺少 Contents/Info.plist。")
            }
        }
        if kind != .app && !info.isRegularFile {
            return .failure(url: url, kind: kind, message: "这不是有效的 .\(kind.rawValue) 文件。")
        }

        var stats = CleanStats()
        cleanItem(at: url, recurse: kind.isBundle, stats: &stats)

        if stats.failureCount > 0 {
            let message: String
            if Self.isOnReadOnlyVolume(at: url) {
                message = "「\(url.lastPathComponent)」位于只读磁盘映像中，无法清除隔离标记。请先把它拖到「应用程序」或桌面，再拖入本工具。"
            } else {
                let example = stats.failedExample
                    .map { "（例如 \(($0 as NSString).lastPathComponent)）" } ?? ""
                message = "有 \(stats.failureCount) 个项目无法清除隔离标记\(example)，未自动打开。请检查文件权限后重试。"
            }
            return TrustReport(
                url: url,
                kind: kind,
                visitedCount: stats.visitedCount,
                removedCount: stats.removedCount,
                failureCount: stats.failureCount,
                opened: false,
                errorMessage: message,
                failedExample: stats.failedExample
            )
        }

        if openAfterClearing {
            return openReports(
                [TrustReport(
                    url: url,
                    kind: kind,
                    visitedCount: stats.visitedCount,
                    removedCount: stats.removedCount,
                    failureCount: 0,
                    opened: false,
                    errorMessage: nil,
                    failedExample: nil
                )],
                launcher: launcher
            )[0]
        }

        return TrustReport(
            url: url,
            kind: kind,
            visitedCount: stats.visitedCount,
            removedCount: stats.removedCount,
            failureCount: 0,
            opened: false,
            errorMessage: nil,
            failedExample: nil
        )
    }

    /// Asks Launch Services to open reports that are ready. Call this on the main thread.
    /// Reports that already failed are returned untouched and are never opened.
    func openReports(
        _ reports: [TrustReport],
        launcher: Launcher? = nil
    ) -> [TrustReport] {
        let open = launcher ?? { NSWorkspace.shared.open($0) }
        return reports.map { report in
            guard report.succeeded else { return report }
            let opened = open(report.url)
            if opened {
                return TrustReport(
                    url: report.url,
                    kind: report.kind,
                    visitedCount: report.visitedCount,
                    removedCount: report.removedCount,
                    failureCount: report.failureCount,
                    opened: true,
                    errorMessage: nil,
                    failedExample: report.failedExample
                )
            }
            return TrustReport(
                url: report.url,
                kind: report.kind,
                visitedCount: report.visitedCount,
                removedCount: report.removedCount,
                failureCount: report.failureCount,
                opened: false,
                errorMessage: "隔离标记已清除，但系统未能自动打开它。请在 Finder 中再试一次。",
                failedExample: report.failedExample
            )
        }
    }

    // MARK: - Traversal

    /// Walks regular entries without ever following a symbolic link. Symlinks are skipped
    /// entirely, so a link inside an app bundle can never affect a file outside the bundle.
    private func cleanItem(at url: URL, recurse: Bool, stats: inout CleanStats) {
        guard let info = Self.itemInfo(at: url) else {
            stats.recordFailure(url)
            return
        }
        if info.isSymbolicLink { return }

        stats.visitedCount += 1
        switch Self.removeQuarantine(at: url) {
        case .removed:
            stats.removedCount += 1
        case .failed:
            stats.recordFailure(url)
        case .absent:
            break
        }

        guard recurse, info.isDirectory else { return }

        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil,
                options: []
            )
        } catch {
            stats.recordFailure(url)
            return
        }
        for child in children {
            cleanItem(at: child, recurse: true, stats: &stats)
        }
    }

    private static func itemInfo(at url: URL) -> ItemInfo? {
        var st = Darwin.stat()
        let status: Int32 = url.withUnsafeFileSystemRepresentation { path in
            guard let path = path else { return -1 }
            return lstat(path, &st)
        }
        guard status == 0 else { return nil }
        let type = st.st_mode & mode_t(S_IFMT)
        return ItemInfo(
            isDirectory: type == mode_t(S_IFDIR),
            isRegularFile: type == mode_t(S_IFREG),
            isSymbolicLink: type == mode_t(S_IFLNK)
        )
    }

    private static func removeQuarantine(at url: URL) -> RemovalResult {
        let result: Int32 = url.withUnsafeFileSystemRepresentation { path in
            guard let path = path else {
                errno = EINVAL
                return -1
            }
            return removexattr(path, quarantineAttribute, 0)
        }
        if result == 0 { return .removed }
        if errno == ENOATTR { return .absent }
        return .failed
    }

    private static func isOnReadOnlyVolume(at url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
    }
}
