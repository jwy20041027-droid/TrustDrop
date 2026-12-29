import AppKit
import Darwin
import Foundation
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var rootView: RootView!
    private let service = TrustService()
    private let workQueue = DispatchQueue(label: "local.trustdrop.work", qos: .userInitiated)
    private var isProcessing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()

        let frame = NSRect(x: 0, y: 0, width: 560, height: 650)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "安心打开"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(hex: 0xF2F6FD)
        window.hasShadow = true
        window.isReleasedWhenClosed = false

        let root = RootView(frame: frame)
        root.appearance = NSAppearance(named: .aqua)
        root.onDrop = { [weak self] urls in self?.handle(urls) }
        root.onBrowse = { [weak self] in self?.chooseFiles() }
        window.contentView = root
        window.setFrame(frame, display: false)
        window.center()
        window.makeKeyAndOrderFront(nil)

        self.window = window
        self.rootView = root
        NSApp.activate(ignoringOtherApps: true)

        // Developer-only UI previews, enabled with:
        // defaults write local.trustdrop.app UITestScenario -string <scenario>
        // Scenarios: busy, success-app, success-clean, success-dmg, success-pkg,
        // failure, launch-failure, multi, mixed, panel, process-path (with UITestPath)
        if let scenario = UserDefaults.standard.string(forKey: "UITestScenario") {
            applyPreview(scenario)
        }
    }

    private func applyPreview(_ scenario: String) {
        let appURL = URL(fileURLWithPath: "/Applications/Demo Studio.app")
        let dmgURL = URL(fileURLWithPath: "/Users/roxy/Downloads/Design Suite.dmg")
        let pkgURL = URL(fileURLWithPath: "/Users/roxy/Downloads/Video Tools.pkg")

        func report(
            _ url: URL,
            _ kind: SoftwareKind,
            visited: Int,
            removed: Int,
            opened: Bool = true
        ) -> TrustReport {
            TrustReport(
                url: url,
                kind: kind,
                visitedCount: visited,
                removedCount: removed,
                failureCount: 0,
                opened: opened,
                errorMessage: nil,
                failedExample: nil
            )
        }

        let appReport = report(appURL, .app, visited: 128, removed: 18)
        let cleanAppReport = report(appURL, .app, visited: 128, removed: 0)
        let dmgReport = report(dmgURL, .dmg, visited: 1, removed: 1)
        let pkgReport = report(pkgURL, .pkg, visited: 1, removed: 1)
        let failureReport = TrustReport.failure(
            url: pkgURL,
            kind: .pkg,
            message: "有 2 个项目无法清除隔离标记（例如 locked.pkg），未自动打开。请检查文件权限后重试。"
        )
        let launchFailureReport = TrustReport(
            url: pkgURL,
            kind: .pkg,
            visitedCount: 1,
            removedCount: 1,
            failureCount: 0,
            opened: false,
            errorMessage: "隔离标记已清除，但系统未能自动打开它。请在 Finder 中再试一次。",
            failedExample: nil
        )

        switch scenario {
        case "busy":
            rootView.setBusy(true)
        case "success-app":
            rootView.showResults([appReport])
        case "success-clean":
            rootView.showResults([cleanAppReport])
        case "success-dmg":
            rootView.showResults([dmgReport])
        case "success-pkg":
            rootView.showResults([pkgReport])
        case "failure":
            rootView.showResults([failureReport])
        case "launch-failure":
            rootView.showResults([launchFailureReport])
        case "multi":
            rootView.showResults([appReport, dmgReport, pkgReport])
        case "mixed":
            rootView.showResults([appReport, launchFailureReport])
        case "panel":
            DispatchQueue.main.async { [weak self] in self?.chooseFiles() }
        case "process-path":
            if let path = UserDefaults.standard.string(forKey: "UITestPath") {
                DispatchQueue.main.async { [weak self] in
                    self?.handle([URL(fileURLWithPath: path)])
                }
            }
        default:
            break
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { window.makeKeyAndOrderFront(nil) }
        return true
    }

    // MARK: - Menu

    private func buildMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "安心打开")
        appMenu.addItem(
            withTitle: "关于安心打开",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "隐藏安心打开",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "退出安心打开",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu

        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: "文件")
        let chooseItem = NSMenuItem(
            title: "选择文件…",
            action: #selector(chooseFiles),
            keyEquivalent: "o"
        )
        chooseItem.target = self
        fileMenu.addItem(chooseItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(
            withTitle: "关闭窗口",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        fileMenuItem.submenu = fileMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(
            withTitle: "最小化",
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        windowMenu.addItem(
            withTitle: "缩放",
            action: #selector(NSWindow.performZoom(_:)),
            keyEquivalent: ""
        )
        windowMenuItem.submenu = windowMenu

        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = mainMenu
    }

    // MARK: - Actions

    @objc func chooseFiles() {
        guard !isProcessing else { return }

        let panel = NSOpenPanel()
        panel.title = "选择要信任并打开的软件"
        panel.message = "支持应用（.app）、磁盘映像（.dmg）和安装包（.pkg、.mpkg）"
        panel.prompt = "信任并打开"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.resolvesAliases = true

        var types: [UTType] = [.applicationBundle]
        for ext in ["dmg", "pkg", "mpkg"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        panel.allowedContentTypes = types

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            handle(panel.urls)
        }
    }

    // MARK: - Processing

    private func handle(_ urls: [URL]) {
        guard !isProcessing, !urls.isEmpty else { return }

        var seen = Set<String>()
        let unique = urls.filter { seen.insert($0.standardizedFileURL.path).inserted }

        isProcessing = true
        rootView.setBusy(true)

        workQueue.async { [weak self] in
            guard let self = self else { return }
            // File-system work stays off the main thread; Launch Services is asked to
            // open software only after the cleanup has finished, back on the main thread.
            let cleaned = self.service.process(unique, openAfterClearing: false)
            DispatchQueue.main.async {
                let reports = self.service.openReports(cleaned)
                self.isProcessing = false
                self.rootView.showResults(reports)
            }
        }
    }
}

// MARK: - Entry point

let arguments = Array(CommandLine.arguments.dropFirst())

func printUsage() {
    print("""
    安心打开（TrustDrop）— 拖入软件，清除隔离标记并打开

    用法：
      TrustDrop                              启动图形界面
      TrustDrop --process <路径>… [--no-open]  处理指定文件（默认同时打开）
      TrustDrop --self-test                  运行内置自测
      TrustDrop --version                    显示版本
      TrustDrop --help                       显示本帮助
    """)
}

if let first = arguments.first {
    switch first {
    case "--self-test":
        exit(SelfTest.run())
    case "--version":
        print("TrustDrop 1.0.0")
        exit(0)
    case "--help", "-h":
        printUsage()
        exit(0)
    case "--process":
        var openAfterClearing = true
        var paths: [String] = []
        for argument in arguments.dropFirst() {
            switch argument {
            case "--no-open":
                openAfterClearing = false
            case "--open":
                openAfterClearing = true
            default:
                paths.append(argument)
            }
        }
        guard !paths.isEmpty else {
            fputs("用法：TrustDrop --process <路径>… [--no-open]\n", stderr)
            exit(2)
        }

        let urls = paths.map { URL(fileURLWithPath: $0) }
        let reports = TrustService().process(urls, openAfterClearing: openAfterClearing)
        var allSucceeded = true
        for report in reports {
            if report.succeeded {
                let openText: String
                if openAfterClearing {
                    openText = report.opened ? "已打开" : "未打开"
                } else {
                    openText = "未请求打开"
                }
                print("OK\t\(report.name)\t移除=\(report.removedCount)\t遍历=\(report.visitedCount)\t\(openText)")
            } else {
                allSucceeded = false
                fputs("ERROR\t\(report.name)\t\(report.errorMessage ?? "未知错误")\n", stderr)
            }
        }
        exit(allSucceeded ? 0 : 1)
    default:
        fputs("未知参数：\(first)\n", stderr)
        printUsage()
        exit(2)
    }
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.regular)
application.run()
