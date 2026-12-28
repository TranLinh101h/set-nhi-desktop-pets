import Foundation

/// Sét Nhí's own armour and the fifteen warriors he turns into.
/// Raw values are the sheet names baked by tools/robot_render.c.
enum RobotForm: String, CaseIterable {
    case set, kiem, khien, cung, bua, thuong, ninja, phicong, phao, phep, bang, lua, khoan, trong, rua, ken

    static let transformations = allCases.filter { $0 != .set }

    var title: String {
        switch self {
        case .set: return "Sét Nhí"
        case .kiem: return "Song Kiếm"
        case .khien: return "Khiên Thép"
        case .cung: return "Cung Gió"
        case .bua: return "Búa Đất"
        case .thuong: return "Giáo Nước"
        case .ninja: return "Ninja Đêm"
        case .phicong: return "Phi Công"
        case .phao: return "Pháo Thủ"
        case .phep: return "Pháp Sư"
        case .bang: return "Băng Giá"
        case .lua: return "Hoả Quyền"
        case .khoan: return "Thợ Khoan"
        case .trong: return "Trống Trận"
        case .rua: return "Giáp Rùa"
        case .ken: return "Kèn Lệnh"
        }
    }

    var flies: Bool { self == .phicong || self == .phep }

    /// Usual speed in points per second at normal size.
    var speed: ClosedRange<Double> {
        switch self {
        case .phicong: return 380...680
        case .thuong: return 260...440
        case .ninja: return 240...400
        case .kiem, .lua: return 170...300
        case .phep: return 120...220
        case .bua, .khien, .phao: return 70...115
        case .rua: return 45...70
        default: return 100...170
        }
    }

    /// How far the special move hits, at normal size.
    var reach: CGFloat {
        switch self {
        case .cung, .phao: return 230
        case .phep, .ninja: return 180
        case .thuong, .bang, .khoan: return 105
        default: return 85
        }
    }

    /// How often the special move repeats.
    var actLoops: Int { [.lua, .trong].contains(self) ? 2 : 1 }

    var lines: [String] {
        switch self {
        case .set: return ["Sét Nhí có mặt!", "Điện đầy mình luôn", "Ai gọi chiến binh đó?"]
        case .kiem: return ["Song kiếm hợp bích!", "Xoẹt xoẹt!", "Chém gió là nghề của mình"]
        case .khien: return ["Có mình che cho", "Deadline không qua được đâu!", "Vững như bàn thạch"]
        case .cung: return ["Trăm phát trúng... mười", "Gió lên rồi!", "Ngắm kỹ rồi nha"]
        case .bua: return ["Rầm!", "Xin lỗi hàng xóm tầng dưới", "Búa này nặng hơn mình"]
        case .thuong: return ["Xông lên!", "Nhanh như nước lũ", "Đừng đứng trước mặt mình"]
        case .ninja: return ["Bạn không thấy gì hết nha", "Phi tiêu!", "Suỵt..."]
        case .phicong: return ["Cất cánh!", "Xin mời thắt dây an toàn", "Lộn vòng nè!"]
        case .phao: return ["Khai hoả!", "Bùm! Bùm!", "Bịt tai lại nha"]
        case .phep: return ["Úm ba la!", "Biến bug thành tính năng!", "Đũa này xịn lắm"]
        case .bang: return ["Lạnh chưa?", "Mát như máy lạnh 16 độ", "Đóng băng deadline!"]
        case .lua: return ["Nóng rồi đó!", "Đấm đấm đấm!", "Lửa nghề đang cháy"]
        case .khoan: return ["Khoan! Khoan đã!", "Đào ra bug rồi", "Hàng xóm thông cảm nha"]
        case .trong: return ["Tùng tùng cắc!", "Lên tinh thần nào!", "Cho xin nhịp!"]
        case .rua: return ["Từ từ mà chắc", "Quay đều quay đều", "Trốn vào mai cho lành"]
        case .ken: return ["Tò te tí!", "Có tin, có tin!"]
        }
    }
}

enum RobotAnim: String {
    case idle, move, act, sleep, held, dance

    func frames(_ form: RobotForm) -> Int {
        switch self {
        case .idle, .move: return form == .set ? 12 : 8
        case .act: return 16
        case .sleep, .held: return 8
        case .dance: return 12
        }
    }

    func fps(_ form: RobotForm) -> Double {
        switch self {
        case .idle: return 8
        case .move: return form == .set ? 18 : [.rua, .bua, .khien].contains(form) ? 10 : 14
        case .act: return 14
        case .sleep: return 4
        case .held: return 11
        case .dance: return 15
        }
    }

    var rows: Int { self == .move ? 9 : 1 }
}
