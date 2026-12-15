import Cocoa
import WebKit

let kWinW: CGFloat = 560
let kWinH: CGFloat = 596

// MARK: - shell runner

final class ToolRunner: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    weak var window: NSWindow?
    private var proc: Process?
    private var busy = false
    private let ansi = try! NSRegularExpression(pattern: "\u{001B}\\[[0-9;]*[A-Za-z]", options: [])

    private var toolPath: String {
        Bundle.main.resourceURL!.appendingPathComponent("tools/spotify-no-ads.sh").path
    }

    // MARK: bridge

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "run":
            let task = body["task"] as? String ?? "info"
            let profile = body["profile"] as? String ?? "stealth"
            let silent = body["silent"] as? Bool ?? false
            var args: [String] = []
            if task == "daemon" { args = [body["arg"] as? String ?? "status"] }
            run(task: task, extra: args, profile: profile, silent: silent)
        case "drag":
            guard let win = window, let dx = body["dx"] as? Double, let dy = body["dy"] as? Double else { return }
            var o = win.frame.origin
            o.x += CGFloat(dx)
            o.y -= CGFloat(dy)
            win.setFrameOrigin(o)
        case "close":
            NSApp.terminate(nil)
        case "minimize":
            window?.miniaturize(nil)
        case "open":
            if let s = body["url"] as? String, let u = URL(string: s) { NSWorkspace.shared.open(u) }
        case "openPath":
            if let p = body["path"] as? String {
                let path = (p as NSString).expandingTildeInPath
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
        default:
            break
        }
    }

    // MARK: process

    private func run(task: String, extra: [String], profile: String, silent: Bool) {
        if busy { js("App.busy(false); App.toast('Đang chạy lệnh khác…','warn')"); return }
        busy = true
        js("App.busy(true)")

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [toolPath, task] + extra
        var env = ProcessInfo.processInfo.environment
        env["SPOTIFY_NOADS_PROFILE"] = profile
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env

        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe

        var buffer = Data()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let d = handle.availableData
            guard let self = self else { return }
            if d.isEmpty { return }
            buffer.append(d)
            while let idx = buffer.firstIndex(of: 0x0A) {
                let lineData = buffer[buffer.startIndex...idx]
                buffer.removeSubrange(buffer.startIndex...idx)
                guard let raw = String(data: lineData, encoding: .utf8) else { continue }
                let clean = self.strip(raw)
                if !silent { self.js("App.line(\(self.json(clean)))") }
            }
        }

        p.terminationHandler = { [weak self] proc in
            guard let self = self else { return }
            pipe.fileHandleForReading.readabilityHandler = nil
            if !buffer.isEmpty, let raw = String(data: buffer, encoding: .utf8) {
                let clean = self.strip(raw)
                if !silent { self.js("App.line(\(self.json(clean)))") }
            }
            let code = proc.terminationStatus
            DispatchQueue.main.async {
                self.busy = false
                self.js("App.busy(false)")
                self.js("App.done({task: \(self.json(task)), code: \(code), silent: \(silent ? "true" : "false")})")
            }
        }

        do {
            try p.run()
            self.proc = p
        } catch {
            busy = false
            js("App.busy(false); App.toast('Không chạy được tool','bad')")
        }
    }

    // MARK: helpers

    private func strip(_ s: String) -> String {
        let r = NSRange(s.startIndex..., in: s)
        return ansi.stringByReplacingMatches(in: s, options: [], range: r, withTemplate: "")
            .replacingOccurrences(of: "\r", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func json(_ s: String) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: [s], options: []),
              let t = String(data: d, encoding: .utf8) else { return "\"\"" }
        return String(t.dropFirst().dropLast())
    }

    private func js(_ code: String) {
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(code, completionHandler: nil)
        }
    }
}

// MARK: - app

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate {
    var window: NSWindow!
    var web: WKWebView!
    let runner = ToolRunner()

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()

        window = KeyWindow(contentRect: NSRect(x: 0, y: 0, width: kWinW, height: kWinH),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        window.acceptsMouseMovedEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = false
        window.level = .normal
        window.collectionBehavior = [.fullScreenNone]

        let blur = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: kWinW, height: kWinH))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 6
        blur.layer?.masksToBounds = true
        blur.layer?.borderWidth = 1
        blur.layer?.borderColor = NSColor(white: 0, alpha: 0.55).cgColor
        blur.autoresizingMask = [.width, .height]
        window.contentView = blur

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(runner, name: "bridge")
        cfg.preferences.setValue(true, forKey: "developerExtrasEnabled")

        web = WKWebView(frame: blur.bounds, configuration: cfg)
        web.autoresizingMask = [.width, .height]
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        if #available(macOS 12.0, *) { web.underPageBackgroundColor = .clear }
        blur.addSubview(web)

        runner.webView = web
        runner.window = window

        if let ui = Bundle.main.resourceURL?.appendingPathComponent("ui/index.html") {
            web.loadFileURL(ui, allowingReadAccessTo: ui.deletingLastPathComponent())
            // fonts live under ui/fonts so the read-access scope covers them
        }

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About spotify-no-ads", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide spotify-no-ads", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit spotify-no-ads", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = main
    }
}

// MARK: - window (esc)

final class KeyWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { NSApp.terminate(nil) }
}

// MARK: - boot

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
