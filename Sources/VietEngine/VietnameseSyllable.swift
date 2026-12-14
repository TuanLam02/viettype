/// Phân tích một âm tiết tiếng Việt (có thể đang gõ dở) thành phụ âm đầu, vần chính và phụ âm cuối.
struct SyllableParts {
    /// Chỉ số kết thúc phụ âm đầu (vần bắt đầu tại đây).
    let initialEnd: Int
    /// Chỉ số kết thúc phần nguyên âm (phụ âm cuối bắt đầu tại đây).
    let nucleusEnd: Int
    let count: Int

    var nucleus: Range<Int> { initialEnd..<nucleusEnd }
    var hasFinal: Bool { nucleusEnd < count }
}

enum VietnameseSyllable {
    private static let initials: Set<String> = [
        "", "b", "c", "ch", "d", "g", "gh", "gi", "h", "k", "kh", "l", "m", "n", "ng", "ngh",
        "nh", "p", "ph", "qu", "r", "s", "t", "th", "tr", "v", "x",
    ]
    /// Phụ âm đầu còn đang gõ dở (chưa có nguyên âm), "q" sẽ thành "qu".
    private static let initialPrefixes: Set<String> = initials.union(["q"])

    private static let finals: Set<String> = ["c", "ch", "m", "n", "ng", "nh", "p", "t"]
    static let stopFinals: Set<String> = ["c", "ch", "p", "t"]

    /// Phần nguyên âm hợp lệ, có giữ dấu mũ/móc.
    private static let markedNuclei: [String] = [
        "a", "ă", "â", "e", "ê", "i", "o", "ô", "ơ", "u", "ư", "y",
        "ai", "ao", "au", "ay", "âu", "ây", "eo", "êu", "ia", "iê", "iu", "oa", "oă", "oe", "oi",
        "oo", "ôi", "ơi", "ua", "uâ", "uê", "ui", "uô", "uơ", "uy", "ưa", "ưi", "ưu", "ươ", "yê",
        "iêu", "oai", "oao", "oay", "oeo", "uây", "uôi", "uya", "uyê", "uyu", "ươi", "ươu", "yêu",
    ]
    /// Các phần nguyên âm (kể cả gõ dở) được phép xuất hiện sau khi thêm dấu mũ/móc.
    static let markedNucleusPrefixes: Set<String> = prefixClosure(markedNuclei)

    /// Cùng danh sách ở dạng chữ trơn, dùng để kiểm tra khi người dùng chưa gõ dấu mũ/móc.
    private static let plainNucleusPrefixes: Set<String> = prefixClosure(
        markedNuclei.map { String($0.map(VietnameseLetters.plain(of:))) }
    )
    /// Phần nguyên âm (dạng chữ trơn) được phép đứng trước phụ âm cuối.
    private static let plainNucleiWithFinal: Set<String> = [
        "a", "e", "i", "o", "u", "y", "ie", "ye", "oa", "oe", "oo", "ua", "ue", "uo", "uy", "uye",
    ]
    /// Phần nguyên âm (giữ dấu mũ/móc) được phép đứng trước phụ âm cuối, kể cả dạng chưa gõ đủ
    /// dấu mũ/móc ("tuan" trước khi thành "tuân"). Chặn các vần như "ưan", "ưat".
    private static let markedNucleiWithFinal: Set<String> = plainNucleiWithFinal.union([
        "ă", "â", "ê", "ô", "ơ", "ư", "iê", "yê", "oă", "uâ", "uê", "uô", "ươ", "ưo", "uyê",
    ])

    private static func prefixClosure(_ words: [String]) -> Set<String> {
        var result: Set<String> = []
        for word in words {
            var prefix = ""
            for c in word {
                prefix.append(c)
                result.insert(prefix)
            }
        }
        return result
    }

    private static func isPlainVowel(_ c: Character) -> Bool { "aeiouy".contains(c) }

    /// Tách âm tiết. Trả về nil khi cấu trúc chắc chắn không phải tiếng Việt.
    static func parse(_ word: [Character]) -> SyllableParts? {
        let s = word.map(VietnameseLetters.plain(of:))
        let n = s.count
        var i = 0
        while i < n, !isPlainVowel(s[i]) { i += 1 }
        let consonants = String(s[0..<i])
        // "qu" và "gi" (khi theo sau là nguyên âm khác) là phụ âm đầu.
        if consonants == "q", i < n, s[i] == "u" {
            i += 1
        } else if consonants == "g", i + 1 < n, s[i] == "i", isPlainVowel(s[i + 1]) {
            i += 1
        }
        let initialEnd = i
        while i < n, isPlainVowel(s[i]) { i += 1 }
        let nucleusEnd = i
        while i < n, !isPlainVowel(s[i]) { i += 1 }
        guard i == n else { return nil }
        return SyllableParts(initialEnd: initialEnd, nucleusEnd: nucleusEnd, count: n)
    }

    /// Âm tiết (có thể đang gõ dở) có hợp lệ theo chính tả tiếng Việt hay không.
    static func isValid(_ word: [Character]) -> Bool {
        if word.isEmpty { return true }
        guard let parts = parse(word) else { return false }
        let s = word.map(VietnameseLetters.plain(of:))
        let initial = String(s[0..<parts.initialEnd])
        let nucleus = String(s[parts.nucleus])
        let final = String(s[parts.nucleusEnd...])

        if nucleus.isEmpty {
            return final.isEmpty && initialPrefixes.contains(initial)
        }
        guard initials.contains(initial) else { return false }
        if final.isEmpty { return plainNucleusPrefixes.contains(nucleus) }
        guard finals.contains(final), plainNucleiWithFinal.contains(nucleus),
              markedNucleiWithFinal.contains(markedNucleus(word, parts)) else { return false }
        // Vần tắc (c, ch, p, t) chỉ đi với dấu sắc hoặc nặng.
        if stopFinals.contains(final) {
            let tone = word.map(VietnameseLetters.tone(of:)).first { $0 != 0 } ?? 0
            if ![Tone.none.rawValue, Tone.sac.rawValue, Tone.nang.rawValue].contains(tone) { return false }
        }
        return true
    }

    static func markedNucleus(_ word: [Character], _ parts: SyllableParts) -> String {
        String(word[parts.nucleus].map(VietnameseLetters.base(of:)))
    }

    static func final(_ word: [Character], _ parts: SyllableParts) -> String {
        String(word[parts.nucleusEnd...].map(VietnameseLetters.plain(of:)))
    }

    /// Vị trí đặt dấu thanh.
    /// - modernStyle: true thì đặt "oà, oè, uý"; false thì đặt "òa, òe, úy".
    static func tonePosition(_ word: [Character], _ parts: SyllableParts, modernStyle: Bool) -> Int? {
        let nucleus = Array(parts.nucleus)
        guard !nucleus.isEmpty else { return nil }
        // Ưu tiên nguyên âm có dấu mũ/móc cuối cùng: "ươ" -> ơ, "iê" -> ê.
        if let marked = nucleus.last(where: { VietnameseLetters.hasMark(word[$0]) }) { return marked }
        if nucleus.count == 1 { return nucleus[0] }
        if parts.hasFinal { return nucleus.last }
        if nucleus.count >= 3 { return nucleus[1] }
        let pair = String(nucleus.map { VietnameseLetters.plain(of: word[$0]) })
        if modernStyle, ["oa", "oe", "uy"].contains(pair) { return nucleus[1] }
        return nucleus[0]
    }
}
