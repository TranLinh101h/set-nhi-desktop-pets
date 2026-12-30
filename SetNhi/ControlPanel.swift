import SwiftUI

/// User settings plus the actions the control panel can trigger.
@MainActor
final class Settings: ObservableObject {
    static let sizes: [(title: String, scale: Double)] = [("Tí hon", 0.35), ("Bé", 0.5), ("Nhỏ", 0.75), ("Vừa", 1), ("To", 1.35), ("Siêu to", 1.8)]
    private enum Key { static let scale = "scale", talk = "talk", autoForms = "autoForms", react = "react", remind = "remind", foes = "foes", breakEvery = "breakEvery", wins = "wins", shootDeletes = "shootDeletes", watchServers = "watchServers", robot = "robot", corgi = "corgi", cat = "cat", follow = "follow", beaten = "beaten", restful = "restful", makesWay = "makesWay", hidesFromShots = "hidesFromShots" }
    private let defaults = UserDefaults.standard

    @Published var scale: Double { didSet { defaults.set(scale, forKey: Key.scale); onChange() } }
    @Published var talk: Bool { didSet { defaults.set(talk, forKey: Key.talk); onChange() } }
    @Published var autoForms: Bool { didSet { defaults.set(autoForms, forKey: Key.autoForms); onChange() } }
    @Published var react: Bool { didSet { defaults.set(react, forKey: Key.react); onChange() } }
    @Published var remind: Bool { didSet { defaults.set(remind, forKey: Key.remind); onChange() } }
    /// Bugs drop by on their own.
    @Published var foes: Bool { didSet { defaults.set(foes, forKey: Key.foes); onChange() } }
    /// Minutes between breaks, 0 = off.
    @Published var breakEvery: Int { didSet { defaults.set(breakEvery, forKey: Key.breakEvery); onChange() } }
    @Published var wins: Int { didSet { defaults.set(wins, forKey: Key.wins) } }
    /// Rogue machines beaten so far.
    @Published var beaten: Int { didSet { defaults.set(beaten, forKey: Key.beaten) } }
    /// Everybody lies still while something runs in full screen.
    @Published var restful: Bool { didSet { defaults.set(restful, forKey: Key.restful); onChange() } }
    /// Nobody stands where the user types.
    @Published var makesWay: Bool { didSet { defaults.set(makesWay, forKey: Key.makesWay); onChange() } }
    /// Nobody is in the picture when the user takes a screenshot.
    @Published var hidesFromShots: Bool { didSet { defaults.set(hidesFromShots, forKey: Key.hidesFromShots); onChange() } }
    @Published var reminders: [Reminders.Item] = []
    @Published var shootDeletes: Bool { didSet { defaults.set(shootDeletes, forKey: Key.shootDeletes); onChange() } }
    @Published var watchServers: Bool { didSet { defaults.set(watchServers, forKey: Key.watchServers); onChange() } }
    /// macOS allows seeing the Delete key and the caret.
    @Published var canShoot = false
    @Published var servers: [ServerWatcher.Server] = []
    @Published var focusEnds: Date?
    // Who is on the desktop
    @Published var robot: Bool { didSet { defaults.set(robot, forKey: Key.robot); onChange() } }
    @Published var corgi: Bool { didSet { defaults.set(corgi, forKey: Key.corgi); if !corgi, cat { chosen = .cat }; onChange() } }
    @Published var cat: Bool { didSet { defaults.set(cat, forKey: Key.cat); if !cat, corgi { chosen = .corgi }; onChange() } }
    /// The corgi chases the cursor instead of roaming.
    @Published var follow: Bool { didSet { defaults.set(follow, forKey: Key.follow); onChange() } }
    enum Page: String, CaseIterable { case warrior = "Chiến binh", pets = "Thú cưng", work = "Công việc", settings = "Cài đặt" }
    @Published var page = Page.warrior
    /// Which pet the buttons are for.
    @Published var chosen = Species.corgi
    @Published var needs = Needs()
    /// Electricity the chosen pet has stored, 0...1.
    @Published var power = 0.0
    @Published var trait = ""
    @Published var hasStash = false
    @Published var hasBall = false
    var showsPet: Bool { page == .pets && (corgi || cat) }
    @Published var isVisible = true
    @Published var form = RobotForm.spark
    @Published var thought = ""
    @Published var unread: [RobotBrain.News] = []

    var perform: (Trick) -> Void = { _ in }
    var playTogether: (Duo.Game) -> Void = { _ in }
    var playWithRobot: (Encounters.Game) -> Void = { _ in }
    var playParty: (Party.Game) -> Void = { _ in }
    var transformPet: () -> Void = {}
    var releaseRogue: (Rogue.Kind) -> Void = { _ in }
    var runErrand: (Errand) -> Void = { _ in }
    var throwBall: () -> Void = {}
    var putBallAway: () -> Void = {}
    var onChange: () -> Void = {}
    /// nil = surprise me.
    var become: (RobotForm?) -> Void = { _ in }
    var tryReminder: () -> Void = {}
    var releaseFoe: () -> Void = {}
    /// Minutes, 0 = stop.
    var focus: (Int) -> Void = { _ in }
    var allowDeletes: () -> Void = {}
    var openServer: (Int) -> Void = { _ in }
    var addReminder: (String, Int) -> Void = { _, _ in }
    var removeReminder: (UUID) -> Void = { _ in }
    var refresh: () -> Void = {}
    var toggleVisible: () -> Void = {}
    var loginItem: (get: () -> Bool, set: (Bool) -> Void) = ({ false }, { _ in })

    init() {
        defaults.register(defaults: [Key.scale: 1.0, Key.talk: true, Key.autoForms: true, Key.react: true, Key.remind: true, Key.foes: true, Key.shootDeletes: true, Key.watchServers: true, Key.robot: true, Key.corgi: true, Key.cat: true, Key.restful: true, Key.makesWay: true, Key.hidesFromShots: true])
        scale = defaults.double(forKey: Key.scale)
        talk = defaults.bool(forKey: Key.talk)
        autoForms = defaults.bool(forKey: Key.autoForms)
        react = defaults.bool(forKey: Key.react)
        remind = defaults.bool(forKey: Key.remind)
        foes = defaults.bool(forKey: Key.foes)
        breakEvery = defaults.integer(forKey: Key.breakEvery)
        wins = defaults.integer(forKey: Key.wins)
        beaten = defaults.integer(forKey: Key.beaten)
        restful = defaults.bool(forKey: Key.restful)
        makesWay = defaults.bool(forKey: Key.makesWay)
        hidesFromShots = defaults.bool(forKey: Key.hidesFromShots)
        shootDeletes = defaults.bool(forKey: Key.shootDeletes)
        watchServers = defaults.bool(forKey: Key.watchServers)
        robot = defaults.bool(forKey: Key.robot)
        corgi = defaults.bool(forKey: Key.corgi)
        cat = defaults.bool(forKey: Key.cat)
        follow = defaults.bool(forKey: Key.follow)
        if !corgi, cat { chosen = .cat }
    }
}

/// Always night blue, like his armour.
private enum Palette {
    private static func rgb(_ hex: Int) -> Color { Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let background = rgb(0x0C1330)
    static let card = rgb(0x18224C)
    static let line = rgb(0x2A3870)
    static let ink = rgb(0xEAF4FF)
    static let soft = rgb(0xA3B4DE)
    static let accent = rgb(0x5FE3FF)
    static let onAccent = rgb(0x071028)
    static let alert = rgb(0xFF6B6B)
    static let stage = [rgb(0x2B4BB0), rgb(0x141D47)]
}

/// Shows the control panel below the menu bar icon. Its size never changes while it is open: a popover
/// that grows is pushed up over the edge of the screen, tabs first.
@MainActor
final class ControlPopover: NSObject, NSPopoverDelegate {
    static let size = CGSize(width: 372, height: 660)
    private let popover = NSPopover()
    private let settings: Settings

    init(settings: Settings) {
        self.settings = settings
        super.init()
        popover.behavior = .transient
        popover.delegate = self
        popover.appearance = NSAppearance(named: .darkAqua)
    }

    /// Of the popover's window, while it is shown.
    var frame: CGRect? { popover.isShown ? popover.contentViewController?.view.window?.frame : nil }

    func toggle(from button: NSView) {
        if popover.isShown { popover.performClose(nil); return }
        let room = (button.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        let host = NSHostingController(rootView: ControlPanel(settings: settings))
        host.sizingOptions = []
        popover.contentViewController = host
        popover.contentSize = CGSize(width: Self.size.width, height: min(Self.size.height, room - 30))
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        host.view.window?.makeKey()
    }

    // Drop the SwiftUI tree so its animated preview costs nothing while closed.
    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        Stills.forget()
    }
}

struct ControlPanel: View {
    @ObservedObject var settings: Settings
    @State private var hovered: RobotForm?
    @State private var opensAtLogin = false
    @State private var note = ""
    @State private var minutes = 15
    @State private var hoveredTrick: Trick?
    private var page: Settings.Page { settings.page }

    var body: some View {
        VStack(spacing: 12) {
            stage
            cast
            pages
            // Only this part scrolls; picture, switches and tabs always stay in view.
            ScrollView {
                Group {
                    switch page {
                    case .warrior: warriorPage
                    case .pets: petsPage
                    case .work: workPage
                    case .settings: VStack(spacing: 12) { sizes; toggles }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 2)
            }
            .id(page)                           // every tab starts at its top
            .padding(.horizontal, -14)
            HStack {
                Button(settings.isVisible ? "Giấu đi" : "Gọi ra") { settings.toggleVisible() }
                Spacer()
                Button("Thoát") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.soft)
            .padding(.horizontal, 4)
        }
        .padding(14)
        .frame(width: ControlPopover.size.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.background)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .dark)
        .onAppear { opensAtLogin = settings.loginItem.get(); settings.refresh() }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in settings.refresh() }
    }

    private var pages: some View {
        HStack(spacing: 4) {
            ForEach(Settings.Page.allCases, id: \.self) { item in
                let on = page == item
                Button { settings.page = item } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .foregroundStyle(on ? Palette.ink : Palette.soft)
                        .background(on ? Palette.line : .clear, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var warriorPage: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                wide("Biến hình", strong: true) { settings.become(nil) }
                wide("Thả bug") { settings.releaseFoe() }
                wide("Dạng gốc") { settings.become(.spark) }
                wide("Báo thử") { settings.tryReminder() }.disabled(!settings.remind)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(RobotForm.transformations, id: \.self) { form in
                    FormButton(form: form, isCurrent: settings.form == form, hovered: $hovered) { settings.become(form) }
                }
            }
        }
        .disabled(!settings.isVisible || !settings.robot)
        .opacity(settings.isVisible && settings.robot ? 1 : 0.45)
    }

    private var stageTitle: String {
        if settings.showsPet { return hoveredTrick?.title ?? (settings.chosen == .cat ? "Mèo ngố" : "Corgi") }
        return (hovered ?? settings.form).title
    }

    private var stageNote: String {
        if settings.showsPet { return hoveredTrick == nil ? settings.thought + (settings.trait.isEmpty ? "" : "\nTính nết: \(settings.trait)") : "Bấm để xem em diễn." }
        return hovered != nil ? "Bấm để biến hình." : settings.robot ? settings.thought : "Đang nghỉ, bật lên ở dưới nhé."
    }

    /// Who is on the desktop, one switch each.
    private var cast: some View {
        HStack(spacing: 6) {
            member("Sét Nhí", Stills.of(.spark), $settings.robot)
            member("Corgi", Stills.portrait(.corgi), $settings.corgi)
            member("Mèo", Stills.portrait(.cat), $settings.cat)
        }
    }

    private func member(_ name: String, _ image: CGImage?, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 0) {
            sprite(image).frame(width: 27, height: 34).opacity(on.wrappedValue ? 1 : 0.4)
            Text(name).font(.system(size: 11, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Toggle(name, isOn: on).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Palette.accent)
        }
        .padding(.trailing, 5)
        .frame(maxWidth: .infinity, minHeight: 42)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(on.wrappedValue ? Palette.accent.opacity(0.7) : Palette.line))
    }

    private var petsPage: some View {
        VStack(spacing: 10) {
            if settings.corgi && settings.cat {
                HStack(spacing: 6) {
                    wide("Corgi", strong: settings.chosen == .corgi) { settings.chosen = .corgi }
                    wide("Mèo", strong: settings.chosen == .cat) { settings.chosen = .cat }
                }
            }
            HStack(spacing: 10) {
                mood("No bụng", settings.needs.food, Color(red: 1, green: 0.67, blue: 0.32))
                mood("Năng lượng", settings.needs.energy, Color(red: 0.40, green: 0.74, blue: 1))
                mood("Vui", settings.needs.fun, Color(red: 0.52, green: 0.85, blue: 0.50))
                mood("Thân thiết", settings.needs.love, Color(red: 1, green: 0.48, blue: 0.56))
            }
            heroPart
            section("Trò chơi chung", isOn: !settings.follow) {
                games(Party.Game.classic)
                if settings.chosen == .corgi, settings.corgi { wide(settings.hasStash ? "Đào xương" : "Chôn xương") { settings.runErrand(settings.hasStash ? .digUp : .bury) } }
            }
            section("Tấu hài", isOn: !settings.follow) { games(Party.Game.comedy) }
            section("Chơi với Sét Nhí", isOn: settings.robot && !settings.follow) {
                ForEach(Encounters.Game.allCases.filter { ($0.suits(.corgi) && settings.corgi) || ($0.suits(.cat) && settings.cat) }, id: \.self) { game in
                    wide(game.title) { settings.playWithRobot(game) }
                }
            }
            section(settings.corgi && settings.cat ? "Corgi với mèo" : "Đồ chơi", isOn: !settings.follow) {
                wide("Ném bóng") { settings.throwBall() }
                if settings.hasBall { wide("Cất bóng") { settings.putBallAway() } }
                if settings.corgi && settings.cat {
                    ForEach(settings.hasBall ? Duo.Game.allCases.filter { $0 != .hug } : Duo.Game.allCases, id: \.self) { game in wide(game.title) { settings.playTogether(game) } }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(Trick.menu, id: \.self) { trick in
                    TrickButton(trick: trick, species: settings.chosen, hovered: $hoveredTrick) { settings.perform(trick) }
                }
            }
        }
        .disabled(!settings.isVisible || !(settings.corgi || settings.cat))
        .opacity(settings.isVisible && (settings.corgi || settings.cat) ? 1 : 0.45)
    }

    /// The superheroes and who they fight.
    private var heroPart: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.chosen == .cat ? "Miêu Vuốt" : "Cẩu Sấm").font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text(settings.power >= 0.999 ? "Đầy điện! Giật thêm phát nữa là biến hình" : "Tích điện \(Int(settings.power * 100))%, mỗi lần bị giật được 1/3")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                wide("Biến hình", strong: true) { settings.transformPet() }.frame(width: 88)
            }
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line)
                    Capsule().fill(Palette.accent).frame(width: max(6, space.size.width * settings.power))
                }
            }
            .frame(height: 6)
            .accessibilityElement()
            .accessibilityLabel("Điện tích được")
            .accessibilityValue("\(Int(settings.power * 100))%")
            HStack(spacing: 6) {
                Text("Gọi người máy").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Palette.soft)
                Spacer(minLength: 0)
                ForEach(Rogue.Kind.allCases, id: \.self) { kind in wide(kind.title) { settings.releaseRogue(kind) }.frame(width: 74) }
            }
        }
        .padding(10)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .disabled(settings.follow && settings.chosen == .corgi)
        .opacity(settings.follow && settings.chosen == .corgi ? 0.45 : 1)
    }

    private func section<Content: View>(_ title: String, isOn: Bool, @ViewBuilder _ buttons: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Palette.soft)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) { buttons() }
        }
        .disabled(!isOn)
        .opacity(isOn ? 1 : 0.45)
    }

    private func mood(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 10.5, weight: .semibold, design: .rounded)).foregroundStyle(Palette.soft)
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line)
                    Capsule().fill(color).frame(width: max(6, space.size.width * value))
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value * 100))%")
    }

    private var workPage: some View {
        VStack(spacing: 10) {
            focusPart
            reminderPart
            serverPart
            shootPart
            HStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down").foregroundStyle(Palette.accent)
                Text("Kéo file thả vào robot: ảnh thành bản nhẹ, file khác nén zip. File gốc giữ nguyên.")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.soft)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
        }
    }

    private func games(_ list: [Party.Game]) -> some View {
        ForEach(list.filter { $0.suits(corgi: settings.corgi, cat: settings.cat, robot: settings.robot) }, id: \.self) { game in
            wide(game.title) { settings.playParty(game) }.help(game.hint)
        }
    }

    private var focusPart: some View {
        HStack(spacing: 6) {
            if let end = settings.focusEnds {
                Text("Đang tập trung").font(.system(size: 12.5, weight: .medium, design: .rounded))
                Text(end, style: .timer).font(.system(size: 15, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(Palette.accent)
                Spacer(minLength: 0)
                wide("Dừng") { settings.focus(0) }.frame(width: 64)
            } else {
                Text("Tập trung").font(.system(size: 12.5, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
                ForEach([25, 50, 90], id: \.self) { m in wide("\(m) phút", strong: m == 25) { settings.focus(m) }.frame(width: 72) }
            }
        }
        .padding(10)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .help("Robot đứng canh, không thả bug, giữ thông báo app tới hết giờ.")
    }

    private var serverPart: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Server đang chạy").font(.system(size: 12.5, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
                if !settings.watchServers || settings.servers.isEmpty {
                    Text(settings.watchServers ? "Không có" : "Đang tắt").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(Palette.soft)
                }
            }
            ForEach(settings.servers.prefix(4)) { server in
                HStack(spacing: 7) {
                    Text(verbatim: "\(server.port)").foregroundStyle(Palette.accent).monospacedDigit()
                    Text(server.project).lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Mở") { settings.openServer(server.port) }.buttonStyle(.plain).foregroundStyle(Palette.accent).accessibilityLabel("Mở \(server.project) trong trình duyệt")
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
        }
        .padding(10)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var shootPart: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Bắn chữ khi xoá").font(.system(size: 12.5, weight: .medium, design: .rounded))
                Text(!settings.shootDeletes ? "Đang tắt trong Cài đặt" : settings.canShoot ? "Đã sẵn sàng, nhấn phím xoá thử đi" : "Cần bật quyền Trợ năng cho Sét Nhí")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(settings.shootDeletes && !settings.canShoot ? Palette.alert : Palette.soft)
            }
            Spacer(minLength: 0)
            if settings.shootDeletes, !settings.canShoot { wide("Bật quyền", strong: true) { settings.allowDeletes() }.frame(width: 84) }
        }
        .padding(10)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .help("Chỉ để ý phím xoá và vị trí con trỏ chữ. Không đọc nội dung bạn gõ.")
    }

    private var toggles: some View {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible())], spacing: 0) {
                row("Nhắc thông báo", $settings.remind)
                    .help("Báo khi app hiện số trên icon ở Dock. Không đọc nội dung thông báo.")
                row("Tự làm trò", $settings.autoForms)
                    .help("Robot tự biến hình, thú cưng tự diễn trò.")
                row("Để ý thao tác", $settings.react)
                    .help("Kéo file, gõ phím, mở app, rớt mạng, lắc chuột... Chỉ đếm số phím, không đọc nội dung.")
                row("Nói chuyện", $settings.talk)
                row("Bug ghé chơi", $settings.foes)
                    .help("Bug và người máy tự xuất hiện, vài phút một lần.")
                row("Im khi xem, họp", $settings.restful)
                    .help("Khi xem phim, trình chiếu hay đang dùng micro để họp, cả bọn nằm im trong góc.")
                row("Né ô nhập liệu", $settings.makesWay)
                    .help(settings.canShoot ? "Cả bọn không đứng lên chỗ bạn gõ chữ. Chỉ hỏi vị trí ô, không đọc nội dung." : "Đang đoán theo chỗ bạn bấm chuột. Bật quyền Trợ năng thì né chính xác từng ô.")
                row("Trốn khi chụp hình", $settings.hidesFromShots)
                    .help("Mở công cụ chụp màn hình (⌘⇧4, ⌘⇧5) là cả bọn tàng hình, để ảnh sạch.")
                row("Corgi theo chuột", $settings.follow)
                row("Bắn chữ khi xoá", $settings.shootDeletes)
                row("Theo dõi server", $settings.watchServers)
                row("Mở cùng máy", Binding(get: { opensAtLogin }, set: {
                    settings.loginItem.set($0)
                    opensAtLogin = settings.loginItem.get()
                }))
            }
            .padding(.horizontal, 12)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var stage: some View {
        HStack(spacing: 4) {
            Group {
                if settings.showsPet { TrickPreview(trick: hoveredTrick, species: settings.chosen) } else { FormPreview(form: hovered ?? settings.form, shows: hovered != nil) }
            }
            .frame(width: 128, height: 128)
            .offset(y: 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(stageTitle).font(.system(size: 20, weight: .heavy, design: .rounded))
                Text(stageNote)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.soft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Circle().fill(settings.unread.isEmpty ? Palette.soft.opacity(0.5) : Palette.alert).frame(width: 7, height: 7)
                    Text(newsText).font(.system(size: 11.5, weight: .semibold, design: .rounded)).lineLimit(2)
                }
                .padding(.top, 3)
                Text((settings.wins == 0 ? "Chưa diệt bug nào" : "Đã diệt \(settings.wins) bug") + (settings.beaten == 0 ? "" : ", hạ \(settings.beaten) người máy")).font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(Palette.accent)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 128)
        .background(LinearGradient(colors: Palette.stage, startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var reminderPart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("Nhắc mình...", text: $note)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(Palette.background, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.line))
                    .onSubmit(schedule)
                Picker("Sau", selection: $minutes) {
                    ForEach([1, 5, 10, 15, 30, 45, 60, 120, 180], id: \.self) { m in Text(m < 60 ? "\(m) phút nữa" : "\(m / 60) giờ nữa").tag(m) }
                }
                .labelsHidden()
                .frame(width: 112)
                wide("Hẹn", strong: true, action: schedule).frame(width: 50)
            }
            ForEach(settings.reminders.prefix(3)) { item in
                HStack(spacing: 7) {
                    Text(item.date, style: .time).foregroundStyle(Palette.accent).monospacedDigit()
                    Text(item.text).lineLimit(1)
                    Spacer(minLength: 0)
                    Button { settings.removeReminder(item.id) } label: { Image(systemName: "xmark").frame(width: 22, height: 18).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.soft)
                        .accessibilityLabel("Bỏ lời nhắc \(item.text)")
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            if settings.reminders.count > 3 { Text("và \(settings.reminders.count - 3) lời nhắc nữa").font(.system(size: 11, design: .rounded)).foregroundStyle(Palette.soft) }
            HStack(spacing: 4) {
                Text("Nhắc nghỉ mỗi").font(.system(size: 12.5, weight: .medium, design: .rounded))
                Spacer(minLength: 0)
                ForEach([0, 25, 45, 60], id: \.self) { m in
                    let on = settings.breakEvery == m
                    Button { settings.breakEvery = m } label: {
                        Text(m == 0 ? "Tắt" : "\(m) phút")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .padding(.horizontal, 8)
                            .frame(minHeight: 24)
                            .foregroundStyle(on ? Palette.onAccent : Palette.soft)
                            .background(on ? Palette.accent : .clear, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(10)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private func schedule() {
        settings.addReminder(note, minutes)
        note = ""
    }

    private var newsText: String {
        if !settings.remind { return "Đang tắt nhắc thông báo" }
        if settings.unread.isEmpty { return "Chưa có thông báo nào" }
        return "Chưa xem: " + settings.unread.map { news in news.app + (news.count.map { " \($0)" } ?? "") }.joined(separator: ", ")
    }

    private func wide(_ title: String, strong: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 28)
                .foregroundStyle(strong ? Palette.onAccent : Palette.ink)
                .background(strong ? Palette.accent : Palette.card, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(strong ? Color.clear : Palette.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(Squish())
    }

    private var sizes: some View {
        HStack(spacing: 4) {
            ForEach(Settings.sizes, id: \.scale) { size in
                let on = settings.scale == size.scale
                Button { settings.scale = size.scale } label: {
                    Text(size.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .foregroundStyle(on ? Palette.onAccent : Palette.soft)
                        .background(on ? Palette.accent : .clear, in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private func row(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Text(title).font(.system(size: 12.5, weight: .medium, design: .rounded)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .tint(Palette.accent)
        .frame(height: 34)
    }
}

private struct FormButton: View {
    let form: RobotForm
    let isCurrent: Bool
    @Binding var hovered: RobotForm?
    let action: () -> Void

    var body: some View {
        let on = hovered == form || isCurrent
        Button(action: action) {
            VStack(spacing: 0) {
                sprite(Stills.of(form)).frame(width: 56, height: 56)
                Text(form.title).font(.system(size: 10.5, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
            .background(on ? Palette.line : Palette.card, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(on ? Palette.accent : Palette.line, lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(Squish())
        .onHover { inside in
            if inside { hovered = form } else if hovered == form { hovered = nil }
        }
    }
}

private struct TrickButton: View {
    let trick: Trick
    let species: Species
    @Binding var hovered: Trick?
    let action: () -> Void

    var body: some View {
        let on = hovered == trick
        Button(action: action) {
            VStack(spacing: 0) {
                sprite(Stills.of(trick, species)).frame(width: 44, height: 44)
                Text(trick.title).font(.system(size: 10.5, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 5)
            .background(on ? Palette.line : Palette.card, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(on ? Palette.accent : Palette.line, lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(Squish())
        .onHover { inside in
            if inside { hovered = trick } else if hovered == trick { hovered = nil }
        }
    }
}

/// Plays the hovered trick, or a calm sit.
private struct TrickPreview: View {
    let trick: Trick?
    let species: Species

    var body: some View {
        let p = trick?.preview ?? (anim: .sit, row: 1, still: 0)
        RowPlayer(sheet: species.prefix + p.anim.rawValue, row: p.row, fps: p.anim.fps)
    }
}

/// Plays one row of a sheet, which is decoded in the background.
private struct RowPlayer: View {
    let sheet: String
    let row: Int
    let fps: Double
    @State private var strip: CGImage?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / fps)) { context in
            let frame = Int(context.date.timeIntervalSinceReferenceDate * fps), count = max(1, (strip?.width ?? 0) / SheetStore.sourceCell)
            sprite(strip?.cropping(to: CGRect(x: frame % count * SheetStore.sourceCell, y: 0, width: SheetStore.sourceCell, height: SheetStore.sourceCell)))
        }
        .accessibilityHidden(true)
        .task(id: "\(sheet) \(row)") {
            let next = await Task.detached(priority: .userInitiated) { [sheet, row] in SheetStore.row(sheet, row) }.value
            if !Task.isCancelled { strip = next }
        }
    }
}

/// The current form at rest, or the special move of the hovered one.
private struct FormPreview: View {
    let form: RobotForm
    let shows: Bool

    var body: some View {
        let anim: RobotAnim = shows ? .act : .idle
        RowPlayer(sheet: "bot_\(form.rawValue)_\(anim.rawValue)", row: 0, fps: anim.fps(form))
    }
}

private struct Squish: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

@ViewBuilder private func sprite(_ image: CGImage?) -> some View {
    if let image {
        Image(decorative: image, scale: 2).resizable().interpolation(.high).scaledToFit()
    } else {
        Color.clear
    }
}
