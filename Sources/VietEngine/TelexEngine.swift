/// Bộ xử lý gõ Telex cho một từ đang soạn.
///
/// Engine chỉ giữ từ hiện tại. Lớp giao tiếp với macOS hiển thị `composed`
/// dưới dạng chữ đang soạn và đưa hẳn vào ô nhập liệu khi gặp dấu cách, dấu câu...
/// Nhờ vậy không bao giờ phải gửi phím Backspace giả cho ứng dụng.
public final class TelexEngine {
    /// true: đặt dấu kiểu "oà, uý"; false: kiểu "òa, úy".
    public var modernToneStyle: Bool

    private var word: [Character] = []
    /// Các phím đã gõ, dùng để khôi phục nguyên văn khi từ không phải tiếng Việt.
    private var rawKeys: [Character] = []
    /// Ngừng chuyển đổi cho tới hết từ (từ tiếng Anh, hoặc người dùng vừa huỷ dấu).
    private var literalMode = false
    /// Từ vừa kết thúc bằng dấu cách/dấu câu, và số ký tự đã gõ sau nó. Xoá hết các ký tự đó
    /// thì từ được mở lại để sửa dấu tiếp (gõ "viet ", xoá dấu cách, gõ "j" ra "việt").
    private var previousWord: [Character] = []
    private var charactersAfterPreviousWord = 0

    public init(modernToneStyle: Bool = false) {
        self.modernToneStyle = modernToneStyle
    }

    public var composed: String { String(word) }
    public var isEmpty: Bool { word.isEmpty }

    /// Bỏ từ đang soạn và quên từ trước đó (con trỏ có thể đã đổi chỗ).
    public func reset() {
        clearWord()
        previousWord.removeAll()
        charactersAfterPreviousWord = 0
    }

    /// Kết thúc từ bằng một ký tự không phải chữ cái được gõ ra ô nhập liệu (dấu cách, dấu câu, số).
    /// Từ vừa kết thúc được nhớ lại để mở ra sửa tiếp nếu người dùng xoá ngược về nó.
    public func endWord() {
        if !word.isEmpty {
            previousWord = word
            charactersAfterPreviousWord = 1
        } else if !previousWord.isEmpty {
            charactersAfterPreviousWord += 1
        }
        clearWord()
    }

    private func clearWord() {
        word.removeAll()
        rawKeys.removeAll()
        literalMode = false
    }

    /// Xử lý một phím chữ cái ASCII (a-z, A-Z).
    public func process(_ key: Character) {
        previousWord.removeAll()
        rawKeys.append(key)
        if literalMode {
            word.append(key)
            return
        }

        var next = word
        let result: EditResult
        switch Character(key.lowercased()) {
        case "s": result = applyTone(.sac, to: &next)
        case "f": result = applyTone(.huyen, to: &next)
        case "r": result = applyTone(.hoi, to: &next)
        case "x": result = applyTone(.nga, to: &next)
        case "j": result = applyTone(.nang, to: &next)
        case "z": result = removeTone(from: &next)
        case let k where k == "a" || k == "e" || k == "o": result = applyCircumflex(k, to: &next)
        case "w": result = applyHorn(key, to: &next)
        case "d": result = applyStroke(to: &next)
        default: result = .notApplicable
        }

        switch result {
        case .undone:
            // Gõ lặp phím dấu để huỷ dấu ("ass" -> "as"), giữ nguyên phần còn lại của từ.
            next.append(key)
            word = next
            literalMode = true
            return
        case .notApplicable:
            next.append(key)
        case .applied:
            break
        }

        normalizeTone(&next)
        if VietnameseSyllable.isValid(next) {
            word = next
        } else {
            // Không phải tiếng Việt (ví dụ "class", "windows"): trả lại đúng các phím đã gõ.
            word = rawKeys
            literalMode = true
        }
    }

    /// Người dùng xoá một ký tự. Xoá trong từ đang soạn, hoặc khi đã xoá hết các ký tự gõ sau
    /// từ trước đó thì mở lại từ đó để sửa tiếp. Trả về true nếu từ trước vừa được mở lại.
    @discardableResult
    public func backspace() -> Bool {
        guard word.isEmpty else {
            word.removeLast()
            if word.isEmpty {
                clearWord()
            } else {
                rawKeys = word
                literalMode = !VietnameseSyllable.isValid(word)
            }
            return false
        }
        guard !previousWord.isEmpty else { return false }
        charactersAfterPreviousWord -= 1
        guard charactersAfterPreviousWord == 0 else { return false }
        word = previousWord
        rawKeys = word
        literalMode = !VietnameseSyllable.isValid(word)
        previousWord.removeAll()
        return true
    }

    // MARK: - Các phép biến đổi

    private enum EditResult { case applied, undone, notApplicable }

    private func currentTone(_ w: [Character]) -> Int {
        w.map(VietnameseLetters.tone(of:)).first { $0 != 0 } ?? 0
    }

    private func clearTones(_ w: inout [Character]) {
        w = w.map { VietnameseLetters.withTone($0, 0) }
    }

    private func applyTone(_ tone: Tone, to w: inout [Character]) -> EditResult {
        guard let parts = VietnameseSyllable.parse(w), !parts.nucleus.isEmpty else { return .notApplicable }
        if currentTone(w) == tone.rawValue {
            clearTones(&w)
            return .undone
        }
        let final = VietnameseSyllable.final(w, parts)
        if VietnameseSyllable.stopFinals.contains(final), ![Tone.sac, Tone.nang].contains(tone) {
            return .notApplicable
        }
        guard let pos = VietnameseSyllable.tonePosition(w, parts, modernStyle: modernToneStyle) else {
            return .notApplicable
        }
        clearTones(&w)
        w[pos] = VietnameseLetters.withTone(w[pos], tone.rawValue)
        return .applied
    }

    private func removeTone(from w: inout [Character]) -> EditResult {
        guard currentTone(w) != 0 else { return .notApplicable }
        clearTones(&w)
        return .applied
    }

    /// aa -> â, ee -> ê, oo -> ô (áp dụng được cả khi đã gõ phụ âm cuối: "tuana" -> "tuân").
    private func applyCircumflex(_ letter: Character, to w: inout [Character]) -> EditResult {
        guard let parts = VietnameseSyllable.parse(w) else { return .notApplicable }
        guard let i = parts.nucleus.reversed().first(where: { VietnameseLetters.plain(of: w[$0]) == letter }) else {
            return .notApplicable
        }
        if VietnameseLetters.hasCircumflex(w[i]) {
            w[i] = VietnameseLetters.replacingBase(of: w[i], with: letter)
            return .undone
        }
        let marked: Character = letter == "a" ? "â" : (letter == "e" ? "ê" : "ô")
        var candidate = w
        candidate[i] = VietnameseLetters.replacingBase(of: w[i], with: marked)
        guard VietnameseSyllable.markedNucleusPrefixes.contains(VietnameseSyllable.markedNucleus(candidate, parts)) else {
            return .notApplicable
        }
        w = candidate
        return .applied
    }

    /// w: a -> ă, o -> ơ, u -> ư, uo -> ươ; đứng riêng thì thành ư.
    private func applyHorn(_ key: Character, to w: inout [Character]) -> EditResult {
        guard let parts = VietnameseSyllable.parse(w) else { return .notApplicable }
        let nucleus = Array(parts.nucleus)

        if nucleus.isEmpty {
            w.append(VietnameseLetters.isUpper(key) ? "Ư" : "ư")
            return .applied
        }

        // "uo" được đánh móc cả hai chữ: "nguoiw" -> "người".
        if let k = nucleus.dropLast().first(where: {
            VietnameseLetters.plain(of: w[$0]) == "u" && VietnameseLetters.plain(of: w[$0 + 1]) == "o"
        }) {
            if VietnameseLetters.hasHorn(w[k]), VietnameseLetters.hasHorn(w[k + 1]) {
                w[k] = VietnameseLetters.replacingBase(of: w[k], with: "u")
                w[k + 1] = VietnameseLetters.replacingBase(of: w[k + 1], with: "o")
                return .undone
            }
            w[k] = VietnameseLetters.replacingBase(of: w[k], with: "ư")
            w[k + 1] = VietnameseLetters.replacingBase(of: w[k + 1], with: "ơ")
            return .applied
        }

        if nucleus.contains(where: { VietnameseLetters.hasHorn(w[$0]) }) {
            for i in nucleus where VietnameseLetters.hasHorn(w[i]) {
                w[i] = VietnameseLetters.replacingBase(of: w[i], with: VietnameseLetters.plain(of: w[i]))
            }
            return .undone
        }

        let hornOf: [Character: Character] = ["a": "ă", "â": "ă", "o": "ơ", "ô": "ơ", "u": "ư"]
        for i in nucleus.reversed() {
            guard let horned = hornOf[VietnameseLetters.base(of: w[i])] else { continue }
            var candidate = w
            candidate[i] = VietnameseLetters.replacingBase(of: w[i], with: horned)
            if VietnameseSyllable.markedNucleusPrefixes.contains(VietnameseSyllable.markedNucleus(candidate, parts)) {
                w = candidate
                return .applied
            }
        }
        return .notApplicable
    }

    /// dd -> đ (áp dụng cho chữ d đầu từ).
    private func applyStroke(to w: inout [Character]) -> EditResult {
        guard let first = w.first else { return .notApplicable }
        switch first {
        case "đ": w[0] = "d"; return .undone
        case "Đ": w[0] = "D"; return .undone
        case "d": w[0] = "đ"; return .applied
        case "D": w[0] = "Đ"; return .applied
        default: return .notApplicable
        }
    }

    /// Đặt lại dấu thanh đúng chỗ sau mỗi lần từ thay đổi ("hòa" + "n" -> "hoàn").
    private func normalizeTone(_ w: inout [Character]) {
        let tone = currentTone(w)
        guard tone != 0, let parts = VietnameseSyllable.parse(w),
              let pos = VietnameseSyllable.tonePosition(w, parts, modernStyle: modernToneStyle) else { return }
        clearTones(&w)
        w[pos] = VietnameseLetters.withTone(w[pos], tone)
    }
}
