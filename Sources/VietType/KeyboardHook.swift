import Cocoa
import VietEngine

/// Đánh dấu các phím do chính app gửi, để không xử lý lại chúng.
private let syntheticMarker: Int64 = 0x5649_4554 // "VIET"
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
    private var tap: CFMachPort?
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
        if event.getIntegerValueField(.eventSourceUserData) == syntheticMarker { return passThrough }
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
            // Spotlight, thanh địa chỉ trình duyệt... tự điền rồi bôi đen phần gợi ý phía sau con trỏ.
            // Khi đó phím xoá đầu tiên chỉ xoá phần bôi đen, nên phải xoá thêm một lần.
            let extra = focusedFieldHasSelection() ? 1 : 0
            for _ in 0..<(deleteCount + extra) { postBackspace(proxy: proxy) }
        }
        for character in new[common...] {
            post(unicode: Array(String(character).utf16), proxy: proxy)
        }
    }

    /// Ô nhập liệu đang focus có vùng chữ được bôi đen hay không (hỏi qua Accessibility).
    /// App không trả lời kịp (quá 50 ms) hoặc không hỗ trợ thì coi như không có.
    private func focusedFieldHasSelection() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return false }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return false }
        return range.length > 0
    }

    private func postBackspace(proxy: CGEventTapProxy) {
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: backspaceKeyCode, keyDown: keyDown) else { continue }
            send(event, proxy: proxy)
        }
    }

    private func post(unicode: [UniChar], proxy: CGEventTapProxy) {
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: keyDown) else { continue }
            event.keyboardSetUnicodeString(stringLength: unicode.count, unicodeString: unicode)
            send(event, proxy: proxy)
        }
    }

    private func send(_ event: CGEvent, proxy: CGEventTapProxy) {
        event.flags = []
        event.setIntegerValueField(.eventSourceUserData, value: syntheticMarker)
        event.tapPostEvent(proxy)
    }
}
