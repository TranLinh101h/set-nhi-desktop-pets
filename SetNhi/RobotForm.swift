import Foundation

/// Sét Nhí's own armour and the fifteen warriors he turns into.
/// Raw values are the sheet names baked by tools/robot_render.c.
enum RobotForm: String, CaseIterable {
    case spark, sword, shield, bow, hammer, spear, ninja, pilot, cannon, mage, ice, fire, drill, drums, turtle, herald

    static let transformations = allCases.filter { $0 != .spark }

    var title: String {
        switch self {
        case .spark: return "Sét Nhí"
        case .sword: return "Song Kiếm"
        case .shield: return "Khiên Thép"
        case .bow: return "Cung Gió"
        case .hammer: return "Búa Đất"
        case .spear: return "Giáo Nước"
        case .ninja: return "Ninja Đêm"
        case .pilot: return "Phi Công"
        case .cannon: return "Pháo Thủ"
        case .mage: return "Pháp Sư"
        case .ice: return "Băng Giá"
        case .fire: return "Hoả Quyền"
        case .drill: return "Thợ Khoan"
        case .drums: return "Trống Trận"
        case .turtle: return "Giáp Rùa"
        case .herald: return "Kèn Lệnh"
        }
    }

    var flies: Bool { self == .pilot || self == .mage }

    /// Usual speed in points per second at normal size.
    var speed: ClosedRange<Double> {
        switch self {
        case .pilot: return 380...680
        case .spear: return 260...440
        case .ninja: return 240...400
        case .sword, .fire: return 170...300
        case .mage: return 120...220
        case .hammer, .shield, .cannon: return 70...115
        case .turtle: return 45...70
        default: return 100...170
        }
    }

    /// How far the special move hits, at normal size.
    var reach: CGFloat {
        switch self {
        case .bow, .cannon: return 230
        case .mage, .ninja: return 180
        case .spear, .ice, .drill: return 105
        default: return 85
        }
    }

    /// How often the special move repeats.
    var actLoops: Int { [.fire, .drums].contains(self) ? 2 : 1 }

    var lines: [String] {
        switch self {
        case .spark: return ["Sét Nhí có mặt!", "Điện đầy mình luôn", "Ai gọi chiến binh đó?"]
        case .sword: return ["Song kiếm hợp bích!", "Xoẹt xoẹt!", "Chém gió là nghề của mình"]
        case .shield: return ["Có mình che cho", "Deadline không qua được đâu!", "Vững như bàn thạch"]
        case .bow: return ["Trăm phát trúng... mười", "Gió lên rồi!", "Ngắm kỹ rồi nha"]
        case .hammer: return ["Rầm!", "Xin lỗi hàng xóm tầng dưới", "Búa này nặng hơn mình"]
        case .spear: return ["Xông lên!", "Nhanh như nước lũ", "Đừng đứng trước mặt mình"]
        case .ninja: return ["Bạn không thấy gì hết nha", "Phi tiêu!", "Suỵt..."]
        case .pilot: return ["Cất cánh!", "Xin mời thắt dây an toàn", "Lộn vòng nè!"]
        case .cannon: return ["Khai hoả!", "Bùm! Bùm!", "Bịt tai lại nha"]
        case .mage: return ["Úm ba la!", "Biến bug thành tính năng!", "Đũa này xịn lắm"]
        case .ice: return ["Lạnh chưa?", "Mát như máy lạnh 16 độ", "Đóng băng deadline!"]
        case .fire: return ["Nóng rồi đó!", "Đấm đấm đấm!", "Lửa nghề đang cháy"]
        case .drill: return ["Khoan! Khoan đã!", "Đào ra bug rồi", "Hàng xóm thông cảm nha"]
        case .drums: return ["Tùng tùng cắc!", "Lên tinh thần nào!", "Cho xin nhịp!"]
        case .turtle: return ["Từ từ mà chắc", "Quay đều quay đều", "Trốn vào mai cho lành"]
        case .herald: return ["Tò te tí!", "Có tin, có tin!"]
        }
    }
}

enum RobotAnim: String {
    case idle, move, act, sleep, held, dance

    func frames(_ form: RobotForm) -> Int {
        switch self {
        case .idle, .move: return form == .spark ? 12 : 8
        case .act: return 16
        case .sleep, .held: return 8
        case .dance: return 12
        }
    }

    func fps(_ form: RobotForm) -> Double {
        switch self {
        case .idle: return 8
        case .move: return form == .spark ? 18 : [.turtle, .hammer, .shield].contains(form) ? 10 : 14
        case .act: return 14
        case .sleep: return 4
        case .held: return 11
        case .dance: return 15
        }
    }

    var rows: Int { self == .move ? 9 : 1 }
}
