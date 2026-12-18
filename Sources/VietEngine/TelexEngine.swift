/// Bộ xử lý gõ Telex cho từ đang gõ. Chỉ giữ từ hiện tại và từ vừa gõ xong (để xoá ngược về
/// thì sửa dấu tiếp được); lớp bắt phím so `composed` trước và sau mỗi phím để biết cần sửa chữ nào.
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
            // Từ chỉ toàn chữ w ("www"): giữ đúng các phím đã gõ để gõ địa chỉ web vẫn đúng.
            if rawKeys.count > 2, rawKeys.allSatisfy({ $0 == "w" || $0 == "W" }) { word = rawKeys }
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
        case .reverted:
            // Gõ lặp "w" sau chữ ư do "w" tạo ra: trả lại chữ w ("ww" -> "w", "tww" -> "tw").
            word = next
            literalMode = true
            return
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

        normalizeHorn(&next)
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
                load(word)
            }
            return false
        }
        guard !previousWord.isEmpty else { return false }
        charactersAfterPreviousWord -= 1
        guard charactersAfterPreviousWord == 0 else { return false }
        load(previousWord)
        previousWord.removeAll()
        return true
    }

    /// Thay từ đang soạn bằng chữ thực sự đang nằm trong ô nhập liệu (khi app đã tự sửa từ đó,
    /// ví dụ tự viết hoa chữ đầu câu).
    public func replaceWord(with text: String) {
        load(Array(text))
    }

    /// Nạp một từ đã có dấu làm từ đang soạn. Các phím gốc được suy ra theo Telex ("việt" ->
    /// "vieejt"), để nếu từ hoá ra không phải tiếng Việt thì trả lại chữ không dấu.
    private func load(_ text: [Character]) {
        word = text
        rawKeys = Self.telexKeys(for: text)
        literalMode = !VietnameseSyllable.isValid(word)
    }

    private static func telexKeys(for text: [Character]) -> [Character] {
        let markKey: [Character: Character] = ["â": "a", "ă": "w", "ê": "e", "ô": "o", "ơ": "w", "ư": "w"]
        let toneKeys: [Character] = ["s", "f", "r", "x", "j"]
        // Phím dấu viết hoa theo chữ mang dấu: "VIỆT" -> "VIEEJT".
        func cased(_ key: Character, like c: Character) -> Character {
            VietnameseLetters.isUpper(c) ? Character(key.uppercased()) : key
        }
        var keys: [Character] = []
        var toneKey: Character?
        for c in text {
            if c == "đ" || c == "Đ" {
                keys += [cased("d", like: c), cased("d", like: c)]
                continue
            }
            keys.append(cased(VietnameseLetters.plain(of: c), like: c))
            if VietnameseLetters.isVowel(c) {
                if let mark = markKey[VietnameseLetters.base(of: c)] { keys.append(cased(mark, like: c)) }
                let tone = VietnameseLetters.tone(of: c)
                if tone != 0 { toneKey = cased(toneKeys[tone - 1], like: c) }
            }
        }
        if let toneKey { keys.append(toneKey) }
        return keys
    }

    // MARK: - Các phép biến đổi

    private enum EditResult { case applied, undone, reverted, notApplicable }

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

        let initial = String(w[..<parts.initialEnd].map(VietnameseLetters.plain(of:)))
        let horn: Character = VietnameseLetters.isUpper(key) ? "Ư" : "ư"

        if nucleus.isEmpty {
            // "qu" đã có chữ u, không thêm ư nữa ("quw" giữ nguyên).
            if initial == "qu" { return .notApplicable }
            w.append(horn)
            return .applied
        }

        // "gi" + w -> "giư" ("giwx" -> "giữ"): chữ i ở đây thuộc phụ âm đầu.
        if initial == "g", nucleus.count == 1, !parts.hasFinal, VietnameseLetters.base(of: w[nucleus[0]]) == "i" {
            w.append(horn)
            return .applied
        }

        // Gõ lặp "w" sau chữ ư do chính "w" tạo ra (không gõ chữ u): ư trở lại thành chữ w đã gõ.
        if nucleus.count == 1, VietnameseLetters.base(of: w[nucleus[0]]) == "ư",
           !rawKeys.dropLast().contains(where: { VietnameseLetters.plain(of: $0) == "u" }) {
            w[nucleus[0]] = VietnameseLetters.isUpper(w[nucleus[0]]) ? "W" : "w"
            return .reverted
        }

        // "uo": có âm cuối hoặc nguyên âm theo sau thì móc cả hai ("nguoiw" -> "người");
        // đứng cuối thì chỉ móc chữ o ("thuowr" -> "thuở"), gõ thêm "w" nữa thì móc cả hai.
        if let k = nucleus.dropLast().first(where: {
            VietnameseLetters.plain(of: w[$0]) == "u" && VietnameseLetters.plain(of: w[$0 + 1]) == "o"
        }) {
            let uHorn = VietnameseLetters.hasHorn(w[k]), oHorn = VietnameseLetters.hasHorn(w[k + 1])
            // ơ được tự thêm sau ư ("duwo" -> "dươ"): "w" gõ sau chữ o chỉ xác nhận, không huỷ dấu.
            let typedKeys = rawKeys.dropLast()
            if uHorn, oHorn, let o = typedKeys.lastIndex(where: { VietnameseLetters.plain(of: $0) == "o" }),
               !typedKeys[o...].contains(where: { $0 == "w" || $0 == "W" }) {
                return .applied
            }
            if uHorn, oHorn {
                w[k] = VietnameseLetters.replacingBase(of: w[k], with: "u")
                w[k + 1] = VietnameseLetters.replacingBase(of: w[k + 1], with: "o")
                return .undone
            }
            let closed = parts.hasFinal || k + 2 < parts.nucleusEnd
            if oHorn || uHorn || closed {
                w[k] = VietnameseLetters.replacingBase(of: w[k], with: "ư")
            }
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

    /// "uơ" chỉ đứng cuối từ ("thuở"); có thêm âm cuối hoặc nguyên âm phía sau thì thành "ươ"
    /// ("thuơ" + "ng" -> "thương", "huơ" + "u" -> "hươu"). Không có vần "ưo", nên "ư" + "o"
    /// thành "ươ" ngay ("dduwocj" -> "được").
    private func normalizeHorn(_ w: inout [Character]) {
        guard let parts = VietnameseSyllable.parse(w) else { return }
        for k in parts.nucleus.dropLast() {
            let first = VietnameseLetters.base(of: w[k]), second = VietnameseLetters.base(of: w[k + 1])
            if first == "u", second == "ơ", parts.hasFinal || k + 2 < parts.nucleusEnd {
                w[k] = VietnameseLetters.replacingBase(of: w[k], with: "ư")
            } else if first == "ư", second == "o" {
                w[k + 1] = VietnameseLetters.replacingBase(of: w[k + 1], with: "ơ")
            }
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
