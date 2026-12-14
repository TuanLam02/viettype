import Carbon
import Cocoa
import ServiceManagement

private enum Settings {
    private static let defaults = UserDefaults.standard

    static var vietnamese: Bool {
        get { defaults.object(forKey: "vietnamese") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "vietnamese") }
    }
    static var modernToneStyle: Bool {
        get { defaults.bool(forKey: "modernToneStyle") }
        set { defaults.set(newValue, forKey: "modernToneStyle") }
    }
}

/// Biểu tượng trên thanh menu: "V" khi gõ tiếng Việt, "E" khi gõ tiếng Anh,
/// "⚠︎" khi chưa có quyền, thêm "🔒" khi macOS đang bật Secure Input.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let hook = KeyboardHook()
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        hook.isVietnamese = Settings.vietnamese
        hook.modernToneStyle = Settings.modernToneStyle
        hook.onModeChange = { [weak self] isVietnamese in
            Settings.vietnamese = isVietnamese
            self?.refreshTitle()
        }

        enableLaunchAtLoginOnFirstRun()
        startWhenPermitted()
        // Secure Input (ô mật khẩu, Terminal...) chặn mọi app bắt phím: hiện khoá để anh biết lý do.
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.refreshTitle() }
        refreshTitle()
    }

    /// Lần đầu mở app thì tự bật "Khởi động cùng máy" (tắt được trong menu, app không bật lại).
    private func enableLaunchAtLoginOnFirstRun() {
        let key = "didSetUpLaunchAtLogin"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        try? SMAppService.mainApp.register()
    }

    private func startWhenPermitted() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(prompt), hook.start() { return }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self, AXIsProcessTrusted(), self.hook.start() else { return }
            timer.invalidate()
            self.refreshTitle()
        }
    }

    /// Đang bắt phím được: đã chạy và quyền Accessibility chưa bị thu hồi.
    private var isWorking: Bool { hook.isRunning && AXIsProcessTrusted() }

    private func refreshTitle() {
        var title = isWorking ? (hook.isVietnamese ? "V" : "E") : "⚠︎"
        if isWorking, IsSecureEventInputEnabled() { title += "🔒" }
        if statusItem.button?.title != title { statusItem.button?.title = title }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !isWorking {
            menu.addItem(item("Cần cấp quyền Accessibility…", #selector(openAccessibilitySettings)))
            menu.addItem(.separator())
        }
        if IsSecureEventInputEnabled() {
            let info = NSMenuItem(title: "Một app đang bật Secure Input nên tạm thời không gõ dấu được", action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
            menu.addItem(.separator())
        }

        menu.addItem(item("Gõ tiếng Việt (nhấn ⌃⇧ để đổi)", #selector(toggleVietnamese), on: hook.isVietnamese))
        menu.addItem(item("Đặt dấu oà, uý (thay vì òa, úy)", #selector(toggleToneStyle), on: Settings.modernToneStyle))
        menu.addItem(item("Khởi động cùng máy", #selector(toggleLaunchAtLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(item("Thoát VietType", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    @objc private func toggleVietnamese() { hook.isVietnamese.toggle() }

    @objc private func toggleToneStyle() {
        Settings.modernToneStyle.toggle()
        hook.modernToneStyle = Settings.modernToneStyle
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc private func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
