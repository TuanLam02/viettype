import Cocoa
import VietEngine

/// App tự điền gợi ý và bôi đen phần gợi ý ngay sau con trỏ khi đang gõ.
private let autocompleteApps: Set<String> = ["com.apple.Spotlight"]
/// Nhận ra phím do chính app gửi (theo mã tiến trình nguồn) để không xử lý lại chúng.
private let ownProcessID = Int64(ProcessInfo.processInfo.processIdentifier)
/// Khoảng cách thời điểm tối thiểu giữa các phím app gửi, để mỗi phím có thời điểm riêng
/// như phím thật (giống cách GoTiengViet gửi phím).
private let syntheticEventSpacingNs: UInt64 = 100_000
private let backspaceKeyCode: CGKeyCode = 51

/// Bắt phím toàn hệ thống và thêm dấu tiếng Việt cho từ đang gõ.
///
/// Gõ chữ thường thì phím đi thẳng vào ứng dụng. Chỉ khi cần đổi chữ (thêm dấu,
/// đổi "aa" thành "â"...) app mới chặn phím, xoá phần cũ rồi gõ phần mới.
final class KeyboardHook {
    var isVietnamese = true {
        didSet {
            engine.reset()
            onModeChange?(isVietnamese)
        }
    }
    var modernToneStyle: Bool {
        get { engine.modernToneStyle }
        set { engine.modernToneStyle = newValue }
    }
    var onModeChange: ((Bool) -> Void)?
    private(set) var isRunning = false

    private let engine = TelexEngine()
    /// Tạo phím từ trạng thái bàn phím của phiên đăng nhập, để phím mang đủ thông tin như phím thật.
    private let eventSource = CGEventSource(stateID: .combinedSessionState)
    private var tap: CFMachPort?
    private var lastSyntheticTimestamp: CGEventTimestamp = 0
    /// Đang giữ Ctrl+Shift mà chưa bấm phím nào khác: nhả ra thì đổi Việt/Anh.
    private var toggleShortcutPending = false

    /// Bắt đầu bắt phím. Trả về false nếu chưa được cấp quyền Accessibility.
    func start() -> Bool {
        if isRunning { return true }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, userInfo in
                let hook = Unmanaged<KeyboardHook>.fromOpaque(userInfo!).takeUnretainedValue()
                return hook.handle(proxy: proxy, type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        // Đổi sang app khác thì bắt đầu từ mới.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.engine.reset() }

        isRunning = true
        return true
    }

    private func handle(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let passThrough = Unmanaged.passUnretained(event)

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS tạm ngắt khi phản hồi chậm: bật lại ngay để không mất tiếng Việt.
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            engine.reset()
            return passThrough
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            // Bấm chuột có thể đổi vị trí con trỏ: bắt đầu từ mới.
            engine.reset()
            return passThrough
        case .flagsChanged:
            handleToggleShortcut(event.flags)
            return passThrough
        case .keyDown:
            break
        default:
            return passThrough
        }

        toggleShortcutPending = false
        if event.getIntegerValueField(.eventSourceUnixProcessID) == ownProcessID { return passThrough }
        guard isVietnamese else { return passThrough }

        if !event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty {
            engine.reset()
            return passThrough
        }

        if CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)) == backspaceKeyCode {
            engine.backspace()
            return passThrough
        }

        guard let key = typedCharacter(event), key.isASCII, key.isLetter else {
            // Dấu cách, dấu câu, số, Enter, mũi tên...: kết thúc từ.
            engine.reset()
            return passThrough
        }

        let before = Array(engine.composed)
        engine.process(key)
        let after = Array(engine.composed)
        if after == before + [key] { return passThrough }

        replace(before, with: after, proxy: proxy)
        return nil
    }

    private func handleToggleShortcut(_ flags: CGEventFlags) {
        let relevant = flags.intersection([.maskControl, .maskShift, .maskCommand, .maskAlternate])
        let shortcut: CGEventFlags = [.maskControl, .maskShift]
        if relevant == shortcut {
            toggleShortcutPending = true
        } else if relevant.isEmpty {
            if toggleShortcutPending { isVietnamese.toggle() }
            toggleShortcutPending = false
        } else if !shortcut.contains(relevant) {
            toggleShortcutPending = false
        }
    }

    private func typedCharacter(_ event: CGEvent) -> Character? {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
        guard length == 1, let scalar = Unicode.Scalar(buffer[0]) else { return nil }
        return Character(scalar)
    }

    /// Xoá phần khác nhau của từ cũ rồi gõ phần mới.
    private func replace(_ old: [Character], with new: [Character], proxy: CGEventTapProxy) {
        var common = 0
        while common < old.count, common < new.count, old[common] == new[common] { common += 1 }
        let deleteCount = old.count - common

        if deleteCount > 0 {
            // Spotlight tự điền rồi bôi đen phần gợi ý phía sau con trỏ; khi đó phím xoá đầu tiên
            // chỉ xoá phần bôi đen, nên phải xoá thêm một lần. Chỉ hỏi Accessibility ở Spotlight:
            // hỏi các app Chromium/Electron (Zalo, VS Code...) bật chế độ trình đọc màn hình của chúng.
            let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
            let selection = autocompleteApps.contains(app) ? focusedSelection() : nil
            let extra = (selection?.length ?? 0) > 0 ? 1 : 0
            for _ in 0..<(deleteCount + extra) { postBackspace(proxy: proxy) }
        }
        // Gửi cả phần chữ mới trong một phím, giống các bộ gõ khác.
        let inserted = Array(String(new[common...]).utf16)
        if !inserted.isEmpty { post(unicode: inserted, proxy: proxy) }
    }

    /// Vùng chữ đang bôi đen trong ô nhập liệu đang focus (hỏi qua Accessibility).
    /// App không trả lời kịp (quá 50 ms) hoặc không hỗ trợ thì trả về nil.
    private func focusedSelection() -> CFRange? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    private func postBackspace(proxy: CGEventTapProxy) {
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: backspaceKeyCode, keyDown: keyDown) else { continue }
            send(event, proxy: proxy)
        }
    }

    private func post(unicode: [UniChar], proxy: CGEventTapProxy) {
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: eventSource, virtualKey: 0, keyDown: keyDown) else { continue }
            event.keyboardSetUnicodeString(stringLength: unicode.count, unicodeString: unicode)
            send(event, proxy: proxy)
        }
    }

    private func send(_ event: CGEvent, proxy: CGEventTapProxy) {
        // Giữ các cờ hệ thống như phím thật (gồm cờ "không gộp phím"), chỉ bỏ phím bổ trợ.
        // Thiếu các cờ này, Zalo làm mất chữ vừa thêm dấu khi gõ nhanh (đã kiểm chứng).
        event.flags = event.flags
            .subtracting([.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskAlphaShift])
            .union(.maskNonCoalesced)
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        lastSyntheticTimestamp = max(now, lastSyntheticTimestamp + syntheticEventSpacingNs)
        event.timestamp = lastSyntheticTimestamp
        event.tapPostEvent(proxy)
    }
}
