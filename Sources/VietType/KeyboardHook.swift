import Cocoa
import VietEngine

/// App bỏ qua phím xoá do bộ gõ gửi khi đang hiện gợi ý; ở đó chữ được thay qua Accessibility.
private let autocompleteApps: Set<String> = ["com.apple.Spotlight"]
/// Trình duyệt: thanh địa chỉ tự điền phần gợi ý và bôi đen nó ngay sau con trỏ, nên phím xoá
/// đầu tiên chỉ xoá phần bôi đen. Ở đây gõ trước một ký tự đệm (đè lên phần bôi đen, nếu có)
/// rồi xoá thêm một lần. Không hỏi Accessibility để khỏi bật chế độ trình đọc màn hình của Chromium.
private let browserApps: Set<String> = [
    "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
    "org.chromium.Chromium", "com.microsoft.edgemac", "com.microsoft.edgemac.Beta",
    "com.microsoft.edgemac.Dev", "com.microsoft.edgemac.Canary", "com.apple.Safari",
    "com.apple.SafariTechnologyPreview", "com.brave.Browser", "company.thebrowser.Browser",
    "company.thebrowser.dia", "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition",
    "org.mozilla.nightly", "app.zen-browser.zen", "com.kagi.kagimacOS", "com.operasoftware.Opera",
    "com.vivaldi.Vivaldi",
]
/// App gốc của Apple tự sửa chữ sau dấu cách (tự viết hoa đầu câu, tự sửa chính tả). Khi xoá ngược
/// về từ vừa gõ, đọc lại từ đó trong ô nhập liệu qua Accessibility (app gốc trả lời nhanh, không
/// bị chậm như Chromium/Electron) để không sửa dấu trên chữ cũ đã bị app đổi.
private let autocorrectingApps: Set<String> = [
    "com.apple.Notes", "com.apple.TextEdit", "com.apple.MobileSMS", "com.apple.mail",
    "com.apple.iWork.Pages", "com.apple.iWork.Keynote", "com.apple.iWork.Numbers",
    "com.apple.Stickies", "com.apple.reminders",
]
/// Ký tự đệm: khoảng trắng hẹp, thanh địa chỉ không tự điền gợi ý sau ký tự này.
private let placeholderCharacter: UniChar = 0x202F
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
            // Bấm chuột có thể đổi vị trí con trỏ: bắt đầu từ mới. Ctrl+Shift+bấm chuột không
            // phải phím tắt đổi Việt/Anh.
            engine.reset()
            toggleShortcutPending = false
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
            if engine.backspace() { checkReopenedWord() }
            return passThrough
        }

        guard let key = typedCharacter(event), key.isASCII, key.isLetter else {
            if let key = typedCharacter(event), let value = key.asciiValue, (0x20...0x7E).contains(value) {
                // Dấu cách, dấu câu, số: kết thúc từ nhưng nhớ nó, để xoá ngược về thì sửa dấu tiếp được.
                engine.endWord()
            } else {
                // Enter, Tab, Esc, mũi tên...: con trỏ có thể đã đổi chỗ, bắt đầu từ mới.
                engine.reset()
            }
            return passThrough
        }

        let before = Array(engine.composed)
        engine.process(key)
        let after = Array(engine.composed)
        if after == before + [key] { return passThrough }

        replace(before, with: after, proxy: proxy)
        return nil
    }

    /// Từ vừa được mở lại khi xoá ngược về nó. Ở các app tự sửa chữ, đối chiếu với chữ thật trong
    /// ô nhập liệu: chỉ khác hoa/thường thì lấy chữ thật, khác hẳn thì bỏ (không sửa dấu nữa).
    /// Phím xoá lúc này chưa tới app, nên ký tự cuối trước con trỏ vẫn là dấu cách đang bị xoá.
    private func checkReopenedWord() {
        guard let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              autocorrectingApps.contains(app) else { return }
        let remembered = engine.composed
        guard let actual = textBeforeCaret(length: remembered.utf16.count, skipping: 1), actual != remembered else { return }
        if actual.lowercased() == remembered.lowercased() {
            engine.replaceWord(with: actual)
        } else {
            engine.reset()
        }
    }

    /// `length` đơn vị UTF-16 kết thúc cách con trỏ `skipping` đơn vị, đọc qua Accessibility.
    private func textBeforeCaret(length: Int, skipping: Int) -> String? {
        guard let element = focusedElement() else { return nil }
        guard let cursor = selectedRange(of: element), cursor.length == 0,
              cursor.location >= length + skipping else { return nil }
        var range = CFRange(location: cursor.location - skipping - length, length: length)
        guard let rangeValue = AXValueCreate(.cfRange, &range) else { return nil }
        var text: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, rangeValue, &text
        ) == .success else { return nil }
        return text as? String
    }

    private func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.05)
        return element
    }

    private func selectedRange(of element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    private func setSelectedRange(_ range: CFRange, of element: AXUIElement) -> Bool {
        var range = range
        guard let value = AXValueCreate(.cfRange, &range) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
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
            // Spotlight bỏ qua phím xoá đầu tiên sau mỗi chữ gõ khi đang hiện gợi ý (phần gợi ý
            // không nằm trong ô chữ nên không dò được). Vì vậy ở Spotlight thay chữ trực tiếp qua
            // Accessibility: chọn đúng phần cần đổi rồi ghi chữ mới vào, không gửi phím xoá.
            // Khung Spotlight không làm Spotlight thành app trên cùng, nên hỏi macOS app nào đang
            // giữ ô nhập liệu; câu hỏi này không gửi tới app đó, nên không làm chậm Zalo/VS Code.
            let app = focusedApplicationBundleID()
            if let app, autocompleteApps.contains(app) {
                if replaceInFocusedField(removing: String(old[common...]).utf16.count,
                                         inserting: String(new[common...])) { return }
            }
            let isBrowser = NSWorkspace.shared.frontmostApplication?.bundleIdentifier.map(browserApps.contains) ?? false
            if isBrowser { post(unicode: [placeholderCharacter], proxy: proxy) }
            for _ in 0..<(deleteCount + (isBrowser ? 1 : 0)) { postBackspace(proxy: proxy) }
        }
        // Gửi cả phần chữ mới trong một phím, giống các bộ gõ khác.
        let inserted = Array(String(new[common...]).utf16)
        if !inserted.isEmpty { post(unicode: inserted, proxy: proxy) }
    }

    /// Thay `removing` đơn vị UTF-16 ngay trước con trỏ bằng `inserting`, qua Accessibility.
    /// Trả về false khi ô nhập liệu vẫn y như cũ (để gửi phím xoá thay thế). Đã chọn được đoạn chữ
    /// mà không ghi được thì trả con trỏ về chỗ cũ; không trả về được thì dừng hẳn (trả về true),
    /// vì phím xoá lúc đó sẽ xoá cả đoạn đang chọn.
    private func replaceInFocusedField(removing count: Int, inserting text: String) -> Bool {
        guard let element = focusedElement(), let cursor = selectedRange(of: element),
              cursor.length == 0, cursor.location >= count else { return false }
        guard setSelectedRange(CFRange(location: cursor.location - count, length: count), of: element) else { return false }
        if AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success {
            return true
        }
        return !setSelectedRange(cursor, of: element)
    }

    /// Bundle ID của app đang giữ ô nhập liệu có con trỏ.
    private func focusedApplicationBundleID() -> String? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var app: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &app) == .success,
              let app, CFGetTypeID(app) == AXUIElementGetTypeID() else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(app as! AXUIElement, &pid) == .success else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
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
