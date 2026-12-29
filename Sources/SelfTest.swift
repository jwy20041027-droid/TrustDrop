import Darwin
import Foundation

/// Headless regression checks for the quarantine-clearing logic. Run with `--self-test`.
enum SelfTest {
    static func run() -> Int32 {
        let runner = Runner()
        runner.execute()
        return runner.finish()
    }

    private final class Runner {
        private var checks = 0
        private var failures: [String] = []
        private let fm = FileManager.default
        private let service = TrustService()

        private let attr = TrustService.quarantineAttribute
        private let sampleValue = "0083;00000000;TrustDrop;"

        init() {
            // Keep stdout line-buffered so the CLI test logs appear in order.
            setvbuf(stdout, nil, _IOLBF, 0)
        }

        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            if !condition() { failures.append(message) }
        }

        func finish() -> Int32 {
            if failures.isEmpty {
                print("PASS — \(checks) 项检查全部通过")
                return 0
            }
            print("FAIL — \(failures.count) / \(checks) 项检查失败")
            for failure in failures { print("  ✗ \(failure)") }
            return 1
        }

        // MARK: - xattr helpers

        private func setQuarantine(_ path: String) -> Bool {
            sampleValue.withCString { value in
                setxattr(path, attr, value, strlen(value), 0, 0) == 0
            }
        }

        private func hasQuarantine(_ path: String) -> Bool {
            getxattr(path, attr, nil, 0, 0, 0) >= 0
        }

        // MARK: - fixture helpers

        private func makeDirectory(_ path: String) throws {
            try fm.createDirectory(atPath: path, withIntermediateDirectories: true)
        }

        private func write(_ path: String, _ contents: String = "fixture") throws {
            try makeDirectory((path as NSString).deletingLastPathComponent)
            guard fm.createFile(atPath: path, contents: Data(contents.utf8)) else {
                throw NSError(domain: "SelfTest", code: 1, userInfo: [NSFilePathErrorKey: path])
            }
        }

        private func makeBundle(_ root: String) throws {
            try write(root + "/Contents/Info.plist", """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict><key>CFBundleExecutable</key><string>Sample</string></dict></plist>
            """)
            try write(root + "/Contents/MacOS/Sample", "#!/bin/sh\nexit 0\n")
            try makeDirectory(root + "/Contents/Resources")
            try makeDirectory(root + "/Contents/Frameworks")
        }

        // MARK: - tests

        func execute() {
            let base = fm.temporaryDirectory
                .appendingPathComponent("TrustDropSelfTest-\(UUID().uuidString)", isDirectory: true)
            do {
                try makeDirectory(base.path)
            } catch {
                expect(false, "无法创建临时测试目录：\(error.localizedDescription)")
                return
            }
            defer { try? fm.removeItem(at: base) }

            testRecursiveBundleCleanup(base: base)
            testSingleFileKinds(base: base)
            testInputValidation(base: base)
            testLauncherBehavior(base: base)
            testPartialFailureNeverOpens(base: base)
        }

        private func testRecursiveBundleCleanup(base: URL) {
            let app = base.appendingPathComponent("Sample.app")
            let root = app.path
            do {
                try makeBundle(root)
                try write(root + "/Contents/Resources/data.bin")
                try write(root + "/Contents/Resources/zh-Hans.lproj/Localizable.strings")
                try write(root + "/Contents/Resources/.hidden")
                try write(base.appendingPathComponent("external.txt").path)
                try makeDirectory(base.appendingPathComponent("external-dir").path)
                try write(base.appendingPathComponent("external-dir/keep.txt").path)
                try fm.createSymbolicLink(
                    atPath: root + "/Contents/Resources/escape",
                    withDestinationPath: base.appendingPathComponent("external.txt").path
                )
                try fm.createSymbolicLink(
                    atPath: root + "/Contents/Resources/LinkedDir",
                    withDestinationPath: base.appendingPathComponent("external-dir").path
                )
            } catch {
                expect(false, "创建 .app 测试样本失败：\(error.localizedDescription)")
                return
            }

            let inside = [
                root,
                root + "/Contents",
                root + "/Contents/Info.plist",
                root + "/Contents/MacOS",
                root + "/Contents/MacOS/Sample",
                root + "/Contents/Resources",
                root + "/Contents/Resources/data.bin",
                root + "/Contents/Resources/zh-Hans.lproj",
                root + "/Contents/Resources/zh-Hans.lproj/Localizable.strings",
                root + "/Contents/Resources/.hidden",
                root + "/Contents/Frameworks",
            ]
            let outsider = base.appendingPathComponent("external.txt").path
            let outsiderNested = base.appendingPathComponent("external-dir/keep.txt").path

            var allTagged = true
            for path in inside + [outsider, outsiderNested] {
                allTagged = setQuarantine(path) && allTagged
            }
            expect(allTagged, "测试准备：应为全部样本写入 com.apple.quarantine")

            let report = service.process(app, openAfterClearing: false)
            expect(report.succeeded, "合法 .app 应处理成功，实际错误：\(report.errorMessage ?? "无")")
            expect(report.removedCount == inside.count, "应清除 \(inside.count) 个标记，实际清除 \(report.removedCount)")
            expect(report.visitedCount == inside.count, "应遍历 \(inside.count) 个真实条目（跳过 2 个符号链接），实际 \(report.visitedCount)")
            expect(inside.allSatisfy { !hasQuarantine($0) }, "应用包内所有条目（含隐藏文件）都应清除隔离标记")
            expect(hasQuarantine(outsider), "指向包外的文件符号链接目标不应被修改")
            expect(hasQuarantine(outsiderNested), "指向包外的目录符号链接内容不应被修改")
            print("  ✓ 递归清除 .app 与符号链接隔离")
        }

        private func testSingleFileKinds(base: URL) {
            let dmg = base.appendingPathComponent("Installer.dmg")
            let pkg = base.appendingPathComponent("Package.pkg")
            do {
                try write(dmg.path)
                try write(pkg.path)
            } catch {
                expect(false, "创建单文件样本失败：\(error.localizedDescription)")
                return
            }
            expect(setQuarantine(dmg.path), "测试准备：应为 .dmg 写入隔离标记")

            let dmgReport = service.process(dmg, openAfterClearing: false)
            expect(dmgReport.succeeded, ".dmg 应处理成功")
            expect(dmgReport.removedCount == 1, ".dmg 应清除 1 个标记，实际 \(dmgReport.removedCount)")
            expect(!hasQuarantine(dmg.path), ".dmg 的隔离标记应被清除")

            let pkgReport = service.process(pkg, openAfterClearing: false)
            expect(pkgReport.succeeded, "没有隔离标记的 .pkg 也应视为成功")
            expect(pkgReport.removedCount == 0, "没有隔离标记时移除数应为 0")
            expect(pkgReport.opened == false, "关闭自动打开时不应标记为已打开")
            print("  ✓ .dmg / .pkg 单文件处理")
        }

        private func testInputValidation(base: URL) {
            let txt = base.appendingPathComponent("notes.txt")
            let fakeApp = base.appendingPathComponent("Fake.app")
            let emptyApp = base.appendingPathComponent("Empty.app")
            let fakeDmg = base.appendingPathComponent("Fake.dmg")
            let linkApp = base.appendingPathComponent("Link.app")
            let missing = base.appendingPathComponent("Ghost.pkg")
            do {
                try write(txt.path, "not software")
                try write(fakeApp.path)
                try makeDirectory(emptyApp.path)
                try write(emptyApp.path + "/inside.txt")
                try makeDirectory(fakeDmg.path)
                try makeDirectory((base.appendingPathComponent("Real.app").path))
                try makeBundle(base.appendingPathComponent("Real.app").path)
                try fm.createSymbolicLink(atPath: linkApp.path, withDestinationPath: base.appendingPathComponent("Real.app").path)
            } catch {
                expect(false, "创建校验样本失败：\(error.localizedDescription)")
                return
            }
            let tagged = [txt.path, fakeApp.path, emptyApp.path + "/inside.txt", fakeDmg.path, base.appendingPathComponent("Real.app").path]
            for path in tagged { _ = setQuarantine(path) }

            let txtReport = service.process(txt, openAfterClearing: false)
            expect(!txtReport.succeeded && (txtReport.errorMessage ?? "").contains("仅支持"), "未知扩展名应被拒绝并给出支持格式提示")
            expect(hasQuarantine(txt.path), "被拒绝的文件不应被改动")

            let fakeAppReport = service.process(fakeApp, openAfterClearing: false)
            expect(!fakeAppReport.succeeded && (fakeAppReport.errorMessage ?? "").contains(".app"), "普通文件改名为 .app 应被拒绝")
            expect(hasQuarantine(fakeApp.path), "无效 .app 文件不应被改动")

            let emptyAppReport = service.process(emptyApp, openAfterClearing: false)
            expect(!emptyAppReport.succeeded && (emptyAppReport.errorMessage ?? "").contains("Info.plist"), "缺少 Info.plist 的目录不应被当作应用")
            expect(hasQuarantine(emptyApp.path + "/inside.txt"), "无效 .app 内的文件不应被改动")

            let fakeDmgReport = service.process(fakeDmg, openAfterClearing: false)
            expect(!fakeDmgReport.succeeded && (fakeDmgReport.errorMessage ?? "").contains(".dmg"), "目录改名为 .dmg 应被拒绝")

            let linkReport = service.process(linkApp, openAfterClearing: false)
            expect(!linkReport.succeeded && (linkReport.errorMessage ?? "").contains("符号链接"), "根路径为符号链接时应被拒绝")
            expect(hasQuarantine(base.appendingPathComponent("Real.app").path), "符号链接指向的应用不应被改动")

            let missingReport = service.process(missing, openAfterClearing: false)
            expect(!missingReport.succeeded && (missingReport.errorMessage ?? "").contains("找不到"), "不存在的文件应给出明确错误")
            print("  ✓ 输入类型与路径校验")
        }

        private func testLauncherBehavior(base: URL) {
            let app = base.appendingPathComponent("Sample.app")
            let pkg = base.appendingPathComponent("Package.pkg")

            var launched: [URL] = []
            let appReport = service.process(app, openAfterClearing: true) { url in
                launched.append(url)
                return true
            }
            expect(appReport.succeeded && appReport.opened, "成功清理且启动器返回 true 时应标记为已打开")
            expect(launched == [app], "成功清理后应把原始软件 URL 交给启动器")

            let pkgReport = service.process(pkg, openAfterClearing: true) { url in
                launched.append(url)
                return false
            }
            expect(!pkgReport.succeeded && !pkgReport.opened, "启动器返回 false 时应给出失败反馈")
            expect((pkgReport.errorMessage ?? "").contains("未能自动打开"), "启动失败的错误文案应说明隔离标记已清除但未能打开")
            expect(pkgReport.clearedButNotOpened && !appReport.clearedButNotOpened, "应区分“已清理但未能打开”和“已打开”")

            let txt = base.appendingPathComponent("notes.txt")
            var launchedUnsupported = false
            let txtReport = service.process(txt, openAfterClearing: true) { _ in
                launchedUnsupported = true
                return true
            }
            expect(!txtReport.succeeded && !launchedUnsupported, "被拒绝的文件不应调用启动器")

            let disabledReport = service.process(app, openAfterClearing: false) { _ in
                launchedUnsupported = true
                return true
            }
            expect(disabledReport.succeeded && !disabledReport.opened && !launchedUnsupported, "openAfterClearing 为 false 时不应打开软件")

            var directLaunch = false
            let failed = TrustReport.failure(url: txt, message: "示例失败")
            let openedReports = service.openReports([failed]) { _ in
                directLaunch = true
                return true
            }
            expect(!directLaunch && openedReports.count == 1 && !openedReports[0].succeeded, "openReports 不应尝试打开已经失败的报告")
            print("  ✓ 自动打开与失败反馈")
        }

        private func testPartialFailureNeverOpens(base: URL) {
            let app = base.appendingPathComponent("Partial.app")
            let locked = app.path + "/Contents/Resources/locked.bin"
            do {
                try makeBundle(app.path)
                try write(locked)
            } catch {
                expect(false, "创建部分失败样本失败：\(error.localizedDescription)")
                return
            }
            _ = setQuarantine(app.path)
            _ = setQuarantine(locked)
            let lockedResult = chflags(locked, UInt32(UF_IMMUTABLE))
            expect(lockedResult == 0, "测试准备：应能为 locked.bin 设置不可变标志")
            defer { _ = chflags(locked, 0) }

            var wasOpened = false
            let report = service.process(app, openAfterClearing: true) { _ in
                wasOpened = true
                return true
            }
            expect(!report.succeeded, "只要有一个条目清除失败，整体就应报告失败")
            expect(report.failureCount >= 1 && !report.failedExample!.isEmpty, "部分失败时应记录失败数量与示例路径")
            expect(!report.opened && !wasOpened, "清理不完整时绝对不能自动打开软件")
            expect(report.removedCount >= 1, "无权限条目之外的隔离标记仍应尽量清除")
            expect(hasQuarantine(locked), "不可变文件的隔离标记应保持不变（测试环境预期）")
            expect((report.errorMessage ?? "").contains("无法清除隔离标记"), "部分失败的错误文案应说明原因")
            _ = chflags(locked, 0)
            print("  ✓ 部分失败时不自动打开")
        }
    }
}
