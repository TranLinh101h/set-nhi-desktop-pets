import Foundation

/// Notices moments in the user's day that deserve a comment. Pure logic: Senses tells it what happens,
/// the Director decides who reacts and how.
final class Wits {
    enum Moment: Equatable {
        /// The mouse was shaken, clicked over and over in one place, a key held down or many at once.
        case shaken, hammered, mashed
        /// From one app to the next without an end.
        case restless
        /// About an hour at the computer without getting up.
        case marathon
        case offline, online
        case callEnded
        case crowded(Int)
        case app(String)
        case lateNight, lunch, monday, friday, weekend, yearEnd, newYear, tet(Int)
    }

    var onMoment: (Moment) -> Void = { _ in }
    /// Now and the calendar, replaceable in tests.
    var today: () -> Date = { Date() }
    /// The day each remark was last made, for those that come once a day.
    var said: [String: Int] = [:]
    /// Nobody asks for a break if the reminders already do.
    var asksForBreaks = true

    private var now = 0.0
    private var quietUntil: [String: Double] = [:]
    private var nextRemark = 90.0

    private var last: CGPoint?
    private var heading: CGFloat = 0
    private var travelled: CGFloat = 0
    private var turns: [Double] = []
    private var clicks: [(time: Double, point: CGPoint)] = []
    private var keys: [(time: Double, count: Int)] = []
    private var switches: [(time: Double, app: String)] = []
    private var front = (app: "", since: 0.0)
    private var isUp = true, downSince: Double?, saidOffline = false
    private var worked = 0.0
    private var checkIn = 0.0

    // MARK: Signals

    func moved(to p: CGPoint) {
        defer { last = p }
        guard let last, abs(p.x - last.x) > 0.5 else { return }
        let dx = p.x - last.x, way: CGFloat = dx > 0 ? 1 : -1
        if way != heading {
            if travelled > 45 { turns.append(now) }
            travelled = 0
            heading = way
        }
        travelled += abs(dx)
        turns.removeAll { now - $0 > 1.3 }
        guard turns.count >= 7 else { return }
        turns = []
        tell(.shaken, "shaken", every: 25)
    }

    func clicked(at p: CGPoint) {
        clicks.append((now, p))
        clicks.removeAll { now - $0.time > 2.6 || hypot($0.point.x - p.x, $0.point.y - p.y) > 40 }
        guard clicks.count >= 9 else { return }
        clicks = []
        tell(.hammered, "hammered", every: 90)
    }

    /// Only how many, never which.
    func pressed(_ count: Int) {
        keys.append((now, count))
        keys.removeAll { now - $0.time > 2.5 }
        guard keys.reduce(0, { $0 + $1.count }) > 62 else { return }
        keys = []
        tell(.mashed, "mashed", every: 240)
    }

    func came(forward app: String) {
        guard app != front.app else { return }
        front = (app, now)
        switches.append((now, app))
        switches.removeAll { now - $0.time > 10 }
        guard switches.count >= 8, Set(switches.map(\.app)).count >= 3 else { return }
        switches = []
        tell(.restless, "restless", every: 400)
    }

    func network(isUp up: Bool) {
        guard up != isUp else { return }
        isUp = up
        downSince = up ? nil : now
        if up, saidOffline { saidOffline = false; tell(.online, "online", every: 5) }
    }

    func windows(_ count: Int) { if count >= 22 { daily(.crowded(count), "crowded") } }

    /// The microphone is free again.
    func hungUp(after seconds: Double) { if seconds > 60 { tell(.callEnded, "call", every: 60) } }

    /// `idle`: seconds since the last input of any kind.
    func tick(dt: Double, idle: Double) {
        now += dt
        if let since = downSince, now - since > 4, !saidOffline { saidOffline = true; tell(.offline, "offline", every: 60) }
        worked = idle > 170 ? 0 : idle < 60 ? worked + dt : worked
        checkIn -= dt
        guard checkIn <= 0 else { return }
        checkIn = 5
        guard idle < 25 else { return }
        if worked > 55 * 60 { worked = 0; if asksForBreaks { tell(.marathon, "marathon", every: 600) } }
        guard now >= nextRemark else { return }
        if now - front.since > 20, let key = Self.quips.first(where: { q in q.ids.contains { front.app.lowercased().contains($0) } })?.key, daily(.app(key), "app." + key) { return }
        if let day = occasion() { daily(day.moment, day.key) }
    }

    // MARK: Once is enough

    private func tell(_ moment: Moment, _ key: String, every interval: Double) {
        guard now >= quietUntil[key] ?? 0 else { return }
        quietUntil[key] = now + interval
        onMoment(moment)
    }

    @discardableResult
    private func daily(_ moment: Moment, _ key: String) -> Bool {
        // The night belongs to the day before.
        let day = Calendar.current.ordinality(of: .day, in: .era, for: today().addingTimeInterval(-5 * 3_600)) ?? 0
        guard said[key] != day else { return false }
        said[key] = day
        nextRemark = now + .random(in: 700...1_500)
        onMoment(moment)
        return true
    }

    // MARK: The calendar

    private func occasion() -> (moment: Moment, key: String)? {
        let date = today(), parts = Calendar.current.dateComponents([.month, .day, .weekday, .hour, .minute], from: date)
        let hour = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60, weekday = parts.weekday ?? 1
        func isNew(_ key: String) -> Bool { said[key] != Calendar.current.ordinality(of: .day, in: .era, for: date.addingTimeInterval(-5 * 3_600)) }
        if hour >= 23.3 || hour < 4, isNew("night") { return (.lateNight, "night") }
        guard hour >= 6 else { return nil }
        if parts.month == 12, parts.day == 31, isNew("yearEnd") { return (.yearEnd, "yearEnd") }
        if parts.month == 1, parts.day == 1, isNew("newYear") { return (.newYear, "newYear") }
        if hour >= 11.3, hour < 12.5, isNew("lunch") { return (.lunch, "lunch") }
        if weekday == 2, hour < 11, isNew("monday") { return (.monday, "monday") }
        if weekday == 6, hour >= 15.5, hour < 19, isNew("friday") { return (.friday, "friday") }
        if weekday == 1 || weekday == 7, hour < 19, worked > 900, isNew("weekend") { return (.weekend, "weekend") }
        if isNew("tet"), let days = Self.daysToTet(from: date), days <= 15 || days % 5 == 0 || days == 38 { return (.tet(days), "tet") }
        return nil
    }

    /// Days until the lunar new year, if it is less than 46 away.
    static func daysToTet(from date: Date) -> Int? {
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        return (1...45).first { n in
            let day = lunar.dateComponents([.month, .day], from: date.addingTimeInterval(Double(n) * 86_400))
            return day.month == 1 && day.day == 1
        }
    }

    // MARK: What they say

    /// By app: known by a part of its bundle identifier.
    static let quips: [(key: String, ids: [String], dog: [String], cat: [String])] = [
        ("xcode", ["dt.xcode"], ["Xcode đó hả? Em đi pha cà phê chờ nó build.", "Build lần này được không sếp? Em khấn rồi."], ["Lỗi ký app hả? Ký bằng vuốt tui nè.", "Derived Data ăn hết ổ cứng còn hơn tui ăn cá."]),
        ("studio", ["android.studio"], ["Gradle chạy rồi. Em ngủ tới mai cũng kịp.", "Android Studio mở lên là máy em nóng mông."], ["Gradle: con mèo duy nhất lười hơn tui.", "RAM đâu? À, nó ăn hết rồi."]),
        ("code", ["vscode", "todesktop", "cursor", "jetbrains", "sublimetext", "dev.zed"], ["Dấu chấm phẩy kìa sếp! À quên, Dart cần.", "Code chạy thì đừng đụng nha sếp.", "Chỗ này hôm qua sếp cũng sửa rồi mà?"], ["Bug đó là tính năng. Để yên.", "Code này ai viết? À, sếp.", "Tui đi ngang bàn phím một cái là xong."]),
        ("terminal", ["apple.terminal", "iterm", "warp", "ghostty", "kitty"], ["Chữ chạy như phim hacker luôn!", "Sếp gõ gì mà đen thui vậy? Ngầu ghê."], ["Gõ sai một chữ là có chuyện nha. Tui coi.", "Màn hình đen. Hợp với tâm hồn tui."]),
        ("figma", ["figma"], ["Dịch qua trái 1 pixel nữa là đẹp!", "Logo to lên chút nữa đi sếp!"], ["Chỗ trống này để hình tui vô.", "Final_v7_chốt_thật hả?"]),
        ("adobe", ["photoshop", "illustrator", "aftereffects", "premiere", "lightroom"], ["Bóp eo cho em với sếp!", "Render hả? Em đi dạo một vòng quả đất."], ["Xoá phông đi, chừa tui lại.", "Chỉnh tui thành hổ. Không cần nhiều."]),
        ("excel", ["microsoft.excel", "iwork.numbers"], ["Nhiều ô quá, em lạc đường rồi.", "Tổng cột đó hình như thiếu pate."], ["#REF! là tiếng mèo kêu đó.", "Tui nằm lên ô A1 nha."]),
        ("word", ["microsoft.word", "iwork.pages"], ["Dời hình một chút là trang nào cũng nhảy!", "Kính gửi... kính gửi ai vậy sếp?"], ["Căn lề đẹp đó. Để tui cào thử.", "Dài quá. Tóm lại: meo."]),
        ("slides", ["powerpoint", "iwork.keynote"], ["Slide cuối ghi 'Cảm ơn corgi' nha!", "Hiệu ứng bay vô! Bay vô đi sếp!"], ["Ít chữ thôi, thêm hình mèo.", "Slide 1: tui. Slide 2: cũng tui."]),
        ("zalo", ["zalo"], ["Đã xem mà không trả lời kìa sếp!", "Ting! Ai nhắn đó? Cho em coi."], ["Gửi sticker mèo đi, khỏi giải thích.", "Nhóm gia đình lại gửi hình hoa hả?"]),
        ("mail", ["apple.mail", "outlook", "spark"], ["'Như đã trao đổi'... căng rồi sếp!", "Trả lời 'Dạ em đã nhận' là xong!"], ["Mail này đáng ra là im lặng.", "Đánh dấu chưa đọc rồi ngủ. Cách của tui."]),
        ("finder", ["apple.finder"], ["Màn hình nhiều file quá, em không có chỗ đứng!", "Tải về xong là quên luôn hả sếp?"], ["Thư mục 'Mới (3)' đựng gì vậy?", "Thùng rác kìa. Nằm vừa không ta?"]),
        ("calculator", ["apple.calculator"], ["Lương trừ tiền pate còn bao nhiêu sếp?"], ["Một cộng một bằng hai con cá."]),
        ("settings", ["systempreferences", "systemsettings"], ["Sếp đừng tắt em nha! Em ngoan mà!"], ["Chỉnh gì đó? Đừng đụng tới tui."])]

    static func lines(_ moment: Moment, for species: Species) -> [String] {
        let isCat = species == .cat
        switch moment {
        case .shaken: return isCat ? ["Rồi rồi thấy rồi, lắc chi dữ.", "Con chuột đó còn sống hả?!"] : ["Đây nè sếp! Con trỏ ở đây nè!", "Em tới liền! Có cháy hả?", "Lạc chuột hả? Em ngửi ra rồi!"]
        case .hammered: return isCat ? ["Bấm nữa nó cũng không nhanh hơn đâu.", "Nút đó làm gì ông mà ông đánh nó?"] : ["Hít vô... thở ra... bình tĩnh sếp!", "Nó nghe rồi! Nó đang làm mà!"]
        case .mashed: return isCat ? ["Ai nằm lên bàn phím vậy? Không phải tui nha.", "Gõ kiểu đó tui cũng gõ được."] : ["Phím nào kẹt rồi sếp ơi!", "Sếp ơi, đó là mật khẩu mới hả?"]
        case .restless: return isCat ? ["Đổi qua đổi lại hoài. Chọn một cái đi.", "Tui nhìn mà chóng mặt giùm."] : ["Sếp tìm gì vậy? Để em đi ngửi thử!", "Quên mở app để làm gì rồi đúng không?"]
        case .marathon: return isCat ? ["Ngồi cả tiếng rồi đó. Tui còn biết vươn vai."] : ["Sếp ngồi cả tiếng rồi! Đứng dậy đi!"]
        case .offline: return isCat ? ["Mạng rớt rồi. Hết phim mèo coi.", "Tui có cắn dây đâu. Chưa chứng minh được."] : ["Rớt mạng rồi! Để em đi tìm sóng!", "Mạng chạy đâu mất rồi? Em rượt cho!"]
        case .online: return isCat ? ["Có mạng rồi. Khỏi cảm ơn.", "Cắm lại dây rồi đó. Ủa lộ."] : ["Có mạng lại rồi! Nhờ em sủa đó!", "Em tìm được mạng rồi sếp ơi!"]
        case .callEnded: return isCat ? ["Họp xong rồi hả? Tui nín meo nãy giờ.", "Nói nhiều vậy mà không ai nhắc tui."] : ["Xong rồi hả sếp? Em nín thở nãy giờ!", "Họp gì lâu dữ vậy? Có pate không?"]
        case .crowded(let n): return isCat ? ["\(n) cửa sổ. Mà không cái nào có cá."] : ["\(n) cửa sổ luôn! Nhà mình bán cửa sổ hả sếp?"]
        case .app(let key): return quips.first { $0.key == key }.map { isCat ? $0.cat : $0.dog } ?? []
        case .lateNight: return isCat ? ["Giờ này là giờ của mèo. Sếp đi ngủ đi.", "Khuya vậy còn thức. Đang tập làm mèo hả?"] : ["Khuya rồi sếp, mai bug vẫn còn đó mà.", "Ngủ đi sếp, em canh nhà cho!"]
        case .lunch: return isCat ? ["Trưa rồi. Có cơm chưa, đồ hầu?"] : ["Tới giờ cơm! Bụng em kêu trước rồi nè!"]
        case .monday: return isCat ? ["Thứ hai. Ngày của địa ngục. Tui ngủ tiếp."] : ["Thứ hai rồi! Cố lên sếp, còn có bốn ngày!"]
        case .friday: return isCat ? ["Thứ sáu. Ai còn làm việc là lỗi của người đó."] : ["THỨ SÁU RỒI! Tắt máy chưa sếp?!"]
        case .weekend: return isCat ? ["Cuối tuần mà cũng làm? Tui thấy tội giùm."] : ["Cuối tuần rồi mà sếp! Dắt em đi chơi đi!"]
        case .yearEnd: return isCat ? ["Năm sau tui sẽ ngủ nhiều hơn. Mục tiêu rõ ràng."] : ["Hôm nay ngày cuối năm đó sếp! Nghỉ sớm nha!"]
        case .newYear: return isCat ? ["Năm mới. Vẫn cái chén trống đó."] : ["CHÚC MỪNG NĂM MỚI SẾP ƠI!"]
        case .tet(let n): return isCat ? ["Còn \(n) ngày nữa Tết. Lì xì tui bằng cá."] : ["Còn \(n) ngày nữa là Tết rồi sếp ơi!"]
        }
    }
}
