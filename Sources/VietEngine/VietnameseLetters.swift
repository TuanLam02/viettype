/// Bảng chữ cái tiếng Việt: tách/ghép nguyên âm với dấu thanh, dấu mũ, dấu móc.
/// Mọi ký tự đầu ra đều ở dạng dựng sẵn (NFC).
enum Tone: Int {
    case none = 0, sac, huyen, hoi, nga, nang
}

enum VietnameseLetters {
    /// Mỗi hàng: nguyên âm gốc rồi 5 dấu thanh theo thứ tự sắc, huyền, hỏi, ngã, nặng.
    private static let lowerRows: [[Character]] = [
        "aáàảãạ", "ăắằẳẵặ", "âấầẩẫậ", "eéèẻẽẹ", "êếềểễệ", "iíìỉĩị",
        "oóòỏõọ", "ôốồổỗộ", "ơớờởỡợ", "uúùủũụ", "ưứừửữự", "yýỳỷỹỵ",
    ].map(Array.init)
    private static let upperRows: [[Character]] = [
        "AÁÀẢÃẠ", "ĂẮẰẲẴẶ", "ÂẤẦẨẪẬ", "EÉÈẺẼẸ", "ÊẾỀỂỄỆ", "IÍÌỈĨỊ",
        "OÓÒỎÕỌ", "ÔỐỒỔỖỘ", "ƠỚỜỞỠỢ", "UÚÙỦŨỤ", "ƯỨỪỬỮỰ", "YÝỲỶỸỴ",
    ].map(Array.init)
    /// Chữ cái Latin trơn tương ứng với từng hàng.
    private static let plainOfRow: [Character] = ["a", "a", "a", "e", "e", "i", "o", "o", "o", "u", "u", "y"]

    private struct VowelInfo { let row: Int; let tone: Int; let upper: Bool }

    private static let vowelTable: [Character: VowelInfo] = {
        var table: [Character: VowelInfo] = [:]
        for row in 0..<lowerRows.count {
            for tone in 0..<6 {
                table[lowerRows[row][tone]] = VowelInfo(row: row, tone: tone, upper: false)
                table[upperRows[row][tone]] = VowelInfo(row: row, tone: tone, upper: true)
            }
        }
        return table
    }()

    private static func row(of base: Character) -> Int? {
        lowerRows.firstIndex { $0[0] == base }
    }

    static func isVowel(_ c: Character) -> Bool { vowelTable[c] != nil }

    static func isUpper(_ c: Character) -> Bool {
        if let info = vowelTable[c] { return info.upper }
        return c.isUppercase
    }

    /// Dấu thanh của ký tự (0 nếu không phải nguyên âm hoặc không có dấu).
    static func tone(of c: Character) -> Int { vowelTable[c]?.tone ?? 0 }

    /// Nguyên âm viết thường còn giữ dấu mũ/móc nhưng bỏ dấu thanh, ví dụ "Ể" -> "ê".
    static func base(of c: Character) -> Character {
        if let info = vowelTable[c] { return lowerRows[info.row][0] }
        return Character(c.lowercased())
    }

    /// Chữ Latin trơn viết thường, ví dụ "Ở" -> "o", "Đ" -> "d".
    static func plain(of c: Character) -> Character {
        if let info = vowelTable[c] { return plainOfRow[info.row] }
        if c == "đ" || c == "Đ" { return "d" }
        return Character(c.lowercased())
    }

    /// Ghép lại nguyên âm từ nguyên âm gốc (viết thường), dấu thanh và chữ hoa/thường.
    static func compose(base: Character, tone: Int, upper: Bool) -> Character {
        guard let row = row(of: base) else { return upper ? Character(base.uppercased()) : base }
        return (upper ? upperRows : lowerRows)[row][tone]
    }

    /// Thay nguyên âm gốc nhưng giữ dấu thanh và chữ hoa/thường của ký tự cũ.
    static func replacingBase(of c: Character, with newBase: Character) -> Character {
        compose(base: newBase, tone: tone(of: c), upper: isUpper(c))
    }

    static func withTone(_ c: Character, _ tone: Int) -> Character {
        guard isVowel(c) else { return c }
        return compose(base: base(of: c), tone: tone, upper: isUpper(c))
    }

    /// Nguyên âm có dấu mũ hoặc dấu móc (ă, â, ê, ô, ơ, ư).
    static func hasMark(_ c: Character) -> Bool {
        let b = base(of: c)
        return isVowel(c) && b != plain(of: c)
    }

    static func hasCircumflex(_ c: Character) -> Bool { ["â", "ê", "ô"].contains(base(of: c)) }
    static func hasHorn(_ c: Character) -> Bool { ["ă", "ơ", "ư"].contains(base(of: c)) }
}
