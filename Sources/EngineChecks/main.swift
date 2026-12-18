// Bộ kiểm thử engine Telex. Chạy: swift run EngineChecks
import Foundation
import VietEngine

var failures = 0
var total = 0

/// Gõ chuỗi phím (dấu cách = kết thúc từ, "<" = xoá) và so sánh với kết quả mong đợi.
/// Mô phỏng ô nhập liệu: `text` là phần đã gõ xong, từ đang soạn nằm ngay sau nó.
func check(_ keys: String, _ expected: String, modern: Bool = false, line: UInt = #line) {
    total += 1
    let engine = TelexEngine(modernToneStyle: modern)
    var text = ""
    for key in keys {
        if key == " " {
            text += engine.composed + " "
            engine.endWord()
        } else if key == "<" {
            if engine.isEmpty {
                if !text.isEmpty { text.removeLast() }
                // Từ trước được mở lại: nó chuyển từ phần đã gõ xong sang từ đang soạn.
                if engine.backspace() { text.removeLast(engine.composed.count) }
            } else {
                engine.backspace()
            }
        } else {
            engine.process(key)
        }
    }
    let output = text + engine.composed
    if output != expected {
        failures += 1
        print("FAIL (dòng \(line)): \"\(keys)\" -> \"\(output)\", mong đợi \"\(expected)\"")
    }
}

// Dấu thanh và dấu mũ/móc cơ bản
check("as af ar ax aj", "á à ả ã ạ")
check("aa aw ee oo ow uw dd w", "â ă ê ô ơ ư đ ư")
check("tieengs vieetj", "tiếng việt")
check("xin chaof", "xin chào")
check("khoong", "không")
check("ddaay laf", "đây là")
check("dduwowngf nguowif", "đường người")
check("ruouwj muoons", "rượu muốn")
check("hoawcj", "hoặc")
check("khuyeens nguyeenx", "khuyến nguyễn")
check("gif giaf giuwax gieengs", "gì già giữa giếng")
check("quys quoocs quaf", "quý quốc quà")
check("ngoaif khuya", "ngoài khuya")
check("thuowr huow khuow", "thuở huơ khuơ")
check("thuowwr", "thưở")
check("nguowif huowu thuowng duowngf", "người hươu thương dường")
check("tuowngf truowcs", "tường trước")
check("dduwocj nguwoif tuwong huwou huwongs", "được người tương hươu hướng")
check("dduwowcj nguwowif DDUWOCJ", "được người ĐƯỢC")
check("dduwowwcj", "đuowcj")
check("nhw tw", "như tư")

// Gõ dấu ở cuối từ (gõ tự do)
check("vietej", "việt")
check("tuanaf", "tuần")
check("tuongw", "tương")
check("dongd", "đong")
check("tiesng", "tiéng")
check("tiesnge", "tiếng")

// Dấu kiểu "òa, úy" (mặc định) và kiểu "oà, uý"
check("hoaf thuys hoef", "hòa thúy hòe")
check("hoaf thuys hoef", "hoà thuý hoè", modern: true)
check("hoafn toasn", "hoàn toán")
check("hoafn", "hoàn", modern: true)

// Huỷ dấu bằng cách gõ lặp
check("ass aff aaa aww ddd", "as af aa aw dd")
check("tieengss", "tiêngs")
check("asz", "a")

// Chữ hoa
check("Vieejt Nam", "Việt Nam")
check("VIEETJ NAM", "VIỆT NAM")
check("DDUWOWNGF", "ĐƯỜNG")
check("Ddaay", "Đây")

// Từ tiếng Anh được giữ nguyên
check("class windows hello they ok", "class windows hello they ok")
check("google facebook zalo", "google facebook zalo")

// Vần tắc chỉ nhận dấu sắc, nặng
check("matf", "matf")
check("macs macj", "mác mạc")

// Xoá
check("vieetj<", "việ")
check("vieetj<t", "việt")
check("vieetj<<t", "vit")
check("clas<<<as", "cá")
check("a<", "")

// "w" lặp, "gi"/"qu" + w, vần sai có âm cuối
check("ww www.google.com Www", "w www.google.com Www")
check("tww aww nhww", "tw aw nhw")
check("Ww WW wwww", "W W wwww")
check("giwx giwax", "giữ giữa")
check("quw", "quw")
check("wan wat uwanf", "wan wat uwanf")
check("uwng tuwj", "ưng tự")

// Xoá rồi gõ tiếp chữ không phải tiếng Việt: trả lại phím gốc không dấu
check("vieejt<sh", "vieejsh")
check("VIEEJT<TNAM", "VIEEJTNAM")
check("DDAAY<YK", "DDAAYK")

// Xoá ngược về từ vừa gõ xong để sửa dấu tiếp
check("vieet <j", "việt")
check("tieeng <s", "tiếng")
check("vieetj <z", "viêt")
check("xin chao <f", "xin chào")
check("viet  <j", "viet j")
check("vieet  <<j", "việt")
check("viet <<<s", "ví")
check("class <s", "classs")
check("vieet <j <<<<<as", "á")

print("\(total - failures)/\(total) trường hợp đạt")
if failures > 0 { exit(1) }
