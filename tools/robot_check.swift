// Headless check of RobotBrain and BadgeWatcher. Run: ./tools/check.sh
import Foundation
import ImageIO

@main
enum RobotCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL \(what)") } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)

    static func robot(scale: CGFloat = 1) -> RobotBrain {
        let b = RobotBrain(position: CGPoint(x: 700, y: 300))
        b.areas = [screen]; b.scale = scale
        return b
    }
    static func sane(_ b: RobotBrain, _ label: String) {
        expect(b.position.x.isFinite && b.position.y.isFinite && b.squash > 0.5 && b.squash < 1.5 && b.lift >= 0, "\(label) broken numbers")
        expect(b.frame >= 0 && b.frame < b.anim.frames(b.form), "\(label) frame \(b.frame) of \(b.form) \(b.anim)")
        expect(b.direction >= 0 && b.direction < 16, "\(label) direction")
        expect(b.form == .spark || [.idle, .move, .act].contains(b.anim), "\(label) \(b.form) has no \(b.anim)")
        expect(b.fx.particles.count <= FX.limit, "\(label) particles")
    }
    /// Runs with a slowly circling cursor so that it stays awake.
    static func run(_ b: RobotBrain, _ seconds: Double, rate: Double = 60, cursor: CGPoint? = nil, each: () -> Void = {}) {
        for i in 0..<Int(seconds * rate) {
            let a = Double(i) / rate
            b.tick(dt: 1 / rate, cursor: cursor ?? CGPoint(x: 720 + 400 * cos(a), y: 430 + 250 * sin(a)))
            sane(b, "run"); each()
        }
    }

    @MainActor static func main() {
        // Every form on request, at every size and tick rate
        for rate in [20.0, 60, 120] { for scale in [0.35, 1, 1.8] as [CGFloat] { for form in RobotForm.allCases {
            let b = robot(scale: scale); b.autoForms = false
            b.become(form)
            var acted = false
            run(b, 6, rate: rate) { if b.anim == .act || b.anim == .dance { acted = true } }
            expect(b.form == form, "become \(form)"); expect(acted, "\(form) never performs")
            expect(!b.isTransforming && b.turn == 1 && b.lift == 0, "\(form) stuck in transformation")
        } } }
        // Two hours on its own: roams, uses all forms, stays on the screen
        var seen: [RobotForm: Double] = [:], left = 1e9, right = -1e9, moving = 0.0
        let free = robot(); free.hour = 22
        run(free, 7200, rate: 20) {
            seen[free.form, default: 0] += 0.05
            left = min(left, free.position.x); right = max(right, free.position.x)
            if free.anim == .move { moving += 0.05 }
            expect(screen.insetBy(dx: -2, dy: -2).contains(free.position), "left the screen at \(free.position)")
        }
        expect(seen.count == 16, "only saw \(seen.keys.map(\.rawValue))"); expect(right - left > 1000, "hardly roams")
        expect(moving > 1500 && moving < 6000, "moving \(Int(moving)) s of 7200")
        print("minutes per form:", seen.sorted { $0.value > $1.value }.map { "\($0.key.rawValue) \(Int($0.value / 60))" }.joined(separator: ", "), "| moving \(Int(moving / 72))%")
        // Sleeps while the user is away, wakes with the cursor
        let sleepy = robot(); let still = CGPoint(x: 100, y: 700)
        run(sleepy, 260, rate: 20, cursor: still); expect(sleepy.isAsleep && sleepy.anim == .sleep, "does not sleep"); expect(!sleepy.isLively, "busy while asleep")
        run(sleepy, 1, cursor: CGPoint(x: 300, y: 700)); expect(!sleepy.isAsleep, "does not wake")
        // News: becomes the alarm clock, comes to the cursor, rings, opens on click
        let zalo = RobotBrain.News(id: "zalo", app: "Zalo", count: 3), mail = RobotBrain.News(id: "mail", app: "Mail", count: nil), mouse = CGPoint(x: 200, y: 600)
        func newsRobot() -> (RobotBrain, () -> [String], () -> String?) {
            let b = robot(); var said: [String] = [], opened: String?
            b.onSay = { said.append($0) }; b.onOpen = { opened = $0 }
            return (b, { said }, { opened })
        }
        let (b, said, opened) = newsRobot()
        run(b, 1, cursor: mouse); b.update(unread: [zalo], fresh: [zalo]); run(b, 5, cursor: mouse)
        expect(b.form == .herald, "news without the herald"); expect(hypot(b.position.x - mouse.x, b.position.y - mouse.y) < 260, "stays away with news")
        expect(said().contains { $0.contains("Zalo có 3 thông báo") }, "says \(said())")
        b.poke(); expect(opened() == "zalo" && b.announcing == nil, "click does not open the app")
        run(b, 1300, rate: 20); expect(!said().contains { $0.contains("Nhắc lại") }, "nags after it was opened")
        // Ignored: exactly two reminders. Two apps: both told. Read elsewhere: stops.
        let (c, cSaid, _) = newsRobot(); c.update(unread: [zalo, mail], fresh: [zalo, mail]); run(c, 60, rate: 20)
        expect(cSaid().contains { $0.contains("Mail có thông báo mới") } && cSaid().contains { $0.contains("Zalo") }, "one of two apps missing")
        run(c, 5000, rate: 20); let nags = cSaid().filter { $0.contains("Nhắc lại") && $0.contains("Zalo") }.count
        expect(nags == 2, "\(nags) reminders")
        let (d, dSaid, _) = newsRobot(); d.update(unread: [zalo], fresh: [zalo]); run(d, 4, cursor: mouse); d.update(unread: [], fresh: []); expect(d.announcing == nil, "keeps announcing")
        run(d, 1300, rate: 20); expect(!dSaid().contains { $0.contains("Nhắc lại") }, "reminds of read news")
        // While typing it rings without running over
        let (e, eSaid, _) = newsRobot(); run(e, 0.1, cursor: mouse); let from = e.position
        e.react(to: .keys(3)); e.update(unread: [zalo], fresh: [zalo]); run(e, 1.8, cursor: mouse)
        expect(hypot(e.position.x - from.x, e.position.y - from.y) < 5 && eSaid().contains { $0.contains("Zalo") }, "disturbs typing")
        // Reactions
        for (event, form) in [(Happening.batteryLow, RobotForm.turtle), (.busyMachine, .fire), (.appOpened(.music, "Nhạc"), .drums), (.appOpened(.game, "Cờ"), .sword), (.scrolledWildly, .spear)] {
            let r = robot(); r.autoForms = false; run(r, 26); r.react(to: event); run(r, 6); expect(r.form == form, "\(event) gives \(r.form)")
        }
        let m = robot(); run(m, 1, cursor: still); m.react(to: .dragStarted(files: true)); run(m, 3, cursor: still)
        expect(m.form == .mage && hypot(m.position.x - still.x, m.position.y - still.y) < 260, "does not follow a file"); m.react(to: .dragEnded(files: true)); run(m, 5); expect(m.isLively || m.anim == .idle, "stuck after a drag")
        // Picked up, carried, put down, thrown
        let h = robot(); run(h, 1, cursor: h.position); h.pickUp(); run(h, 1, cursor: CGPoint(x: 400, y: 500)); expect(abs(h.position.x - 400) < 12, "does not hang on the cursor")
        h.letGo(); expect(!h.isHeld, "still held"); run(h, 1, cursor: CGPoint(x: 400, y: 500))
        h.pickUp(); for i in 0..<20 { h.tick(dt: 1 / 60, cursor: CGPoint(x: 400 + Double(i) * 45, y: 500)) }; h.letGo(); run(h, 8)
        expect(screen.contains(h.position), "thrown off the screen")
        // The ninja climbs windows and survives their closing
        let s = robot(); s.autoForms = false; s.become(.ninja); let ledge = Ledge(id: 7, windowX: 300, from: 300, to: 900, y: 620); s.ledges = [ledge]
        var climbed = false; run(s, 400, rate: 20) { if s.perch == 7, s.position.y == 620 { climbed = true; s.ledges = [] ; } else if s.ledges.isEmpty, !climbed { s.ledges = [ledge] } }
        expect(climbed, "never climbs"); expect(s.perch == nil && s.position.y < 700, "hangs in the air")
        // Fights: he wins, with several forms, and lets go of the bug afterwards
        var wins = 0, lengths: [Double] = []
        for n in 0..<40 {
            let f = robot(scale: [0.35, 1, 1.8][n % 3]); f.autoFoes = false; var used = Set<RobotForm>(), won = false, time = 0.0
            f.onWin = { won = true }; run(f, 1, rate: 30); f.releaseFoe(); expect(f.foe != nil, "no bug")
            run(f, 85, rate: 30) { if f.foe != nil { time += 1 / 30.0; used.insert(f.form); expect(screen.insetBy(dx: -2, dy: -2).contains(f.foe!.position), "bug left the screen") } }
            expect(f.foe == nil, "bug never goes"); if won { wins += 1; lengths.append(time); expect(used.count >= 3, "only \(used.count) forms in a fight") }
        }
        expect(wins >= 36, "wins only \(wins) of 40"); print("fights won: \(wins)/40, average \(Int(lengths.reduce(0, +) / Double(max(1, lengths.count)))) s")
        // News comes before the fight; picking him up in the middle is fine; clicks hurt the bug
        let g = robot(); g.autoFoes = false; var gSaid: [String] = []; g.onSay = { gSaid.append($0) }; g.releaseFoe(); run(g, 2, cursor: mouse); g.update(unread: [zalo], fresh: [zalo]); run(g, 8, cursor: mouse)
        expect(gSaid.contains { $0.contains("Zalo") }, "forgets news while fighting"); g.poke(); g.pickUp(); run(g, 1, cursor: mouse); g.letGo(); run(g, 90); expect(g.foe == nil, "fight stuck after a pick-up")
        let k = robot(); k.autoFoes = false; k.releaseFoe(); let victim = k.foe!; for _ in 0..<3 { victim.strike(from: 1) }; expect(!victim.isAlive, "clicks do not hurt"); run(k, 4); expect(k.foe == nil, "dead bug stays")
        // Bugs come by themselves, not while typing, and not when switched off
        let v = robot(); var visits = 0; v.onFoe = { _ in visits += 1 }; run(v, 3600, rate: 20); expect((5...20).contains(visits), "\(visits) bugs in an hour")
        let q = robot(); q.autoFoes = false; q.onFoe = { _ in expect(false, "bug although switched off") }; run(q, 1500, rate: 20)
        let ty = robot(); ty.onFoe = { _ in expect(false, "bug while typing") }; run(ty, 900, rate: 20) { ty.react(to: .keys(1)) }
        // Reminders: on time, once, sorted, removable, saved
        let store = UserDefaults(suiteName: "setnhi.check")!, t0 = Date(timeIntervalSince1970: 1_000_000), r = Reminders(defaults: store)
        for item in r.items { r.remove(item.id) }
        r.add("họp", at: t0 + 600); r.add("  ", at: t0 + 60); r.add("bỏ", at: t0 + 300); r.remove(r.items[1].id)
        expect(Reminders(defaults: store).items == r.items && r.items.count == 2, "reminders are not saved")
        expect(r.due(now: t0 + 59, elapsed: 2, idle: 0).isEmpty, "too early"); expect(r.due(now: t0 + 61, elapsed: 2, idle: 0).first?.text == "Đến giờ rồi!", "empty text"); expect(r.due(now: t0 + 601, elapsed: 2, idle: 0).first?.text == "họp", "on time"); expect(r.items.isEmpty && r.due(now: t0 + 700, elapsed: 2, idle: 0).isEmpty, "said twice")
        r.breakEvery = 25; var breaks = 0; for _ in 0..<3600 { breaks += r.due(now: t0, elapsed: 2, idle: 0).count }; expect(breaks == 4, "\(breaks) breaks in two hours")
        r.breakEvery = 0; r.breakEvery = 25     // start counting afresh
        for i in 0..<3600 { breaks += r.due(now: t0, elapsed: 2, idle: i % 600 < 400 ? 0 : 400).count }; expect(breaks == 4, "break although away often")
        // He says them, waits while nobody is there, repeats a missed one once, survives forgetNews
        let (o, oSaid, oOpened) = newsRobot(); o.autoFoes = false; run(o, 200, rate: 20, cursor: still); o.remind(.init(id: "note:1", app: "", count: nil, text: "uống thuốc")); o.forgetNews(); run(o, 60, rate: 20, cursor: still)
        expect(!oSaid().contains { $0.contains("uống thuốc") }, "talks to an empty chair"); run(o, 400, rate: 20); expect(oSaid().filter { $0.contains("uống thuốc") }.count == 2, "reminder said \(oSaid().filter { $0.contains("uống thuốc") }.count) times")
        let (u, uSaid, _) = newsRobot(); u.autoFoes = false; u.remind(.init(id: "note:2", app: "", count: nil, text: "họp")); run(u, 6, cursor: mouse); u.poke(); run(u, 400, rate: 20); expect(uSaid().filter { $0.contains("họp") }.count == 1 && oOpened() == nil, "repeats an accepted reminder")
        // Deleting: shoots at the caret as a gunner, held keys are thinned out, then back to normal
        let del = robot(); del.autoFoes = false; var fired: [CGPoint] = []; del.onShot = { from, to, _ in fired.append(to); expect(hypot(from.x - del.position.x, from.y - del.position.y) < 140, "shot starts elsewhere") }
        run(del, 1, cursor: mouse); let caret = CGPoint(x: 900, y: 640); del.shoot(at: caret, big: false); expect(fired == [caret], "first shot late")
        for _ in 0..<180 { del.shoot(at: caret, big: false); run(del, 1 / 60.0, cursor: mouse) }
        expect(fired.count > 25 && fired.count < 60, "\(fired.count) shots in 3 s of holding"); expect(del.form == .cannon && !del.facesLeft == (caret.x > del.position.x), "not aiming")
        run(del, 60); expect(del.form != .cannon || del.thought != "Đang bắn chữ", "stuck shooting")
        // Shooting never loses news or a fight
        let (dn, dnSaid, _) = newsRobot(); dn.autoFoes = false; dn.update(unread: [zalo], fresh: [zalo]); run(dn, 20, cursor: mouse) { if Int.random(in: 0..<20) == 0 { dn.shoot(at: caret, big: Bool.random()) } }; expect(dnSaid().contains { $0.contains("Zalo") }, "shooting swallows news")
        let df = robot(); df.autoFoes = false; df.releaseFoe(); run(df, 90, rate: 30) { if Int.random(in: 0..<40) == 0 { df.shoot(at: caret, big: false) } }; expect(df.foe == nil, "shooting breaks the fight")
        // Aiming: the middle of the deleted piece, whatever the app answers
        func at(_ x: CGFloat, _ y: CGFloat = 500, _ h: CGFloat = 20) -> Caret.Found { .caret(CGRect(x: x, y: y, width: 0, height: h)) }
        func aim(_ answers: [Caret.Found], forward: Bool = false, held: Bool = false) -> CGPoint? { var i = -1; return DeleteWatcher.aim(forward: forward, held: held, big: false, guess: CGPoint(x: 7, y: 7), pause: {}) { i += 1; return answers[min(i, answers.count - 1)] }?.point }
        expect(aim([at(110), at(110), at(110), at(100)]) == CGPoint(x: 105, y: 510), "slow app: not the middle of the letter")
        expect(aim([at(400), at(300)]) == CGPoint(x: 350, y: 510), "deleted word"); expect(aim([at(100, 480), at(600, 500)])!.x > 600 && aim([at(100, 480), at(600, 500)])!.x < 610, "joined lines")
        expect(aim([at(100)]) == CGPoint(x: 104.4, y: 510) && aim([at(100)], forward: true) == CGPoint(x: 104.4, y: 510), "caret stays"); expect(aim([at(110), at(100)], held: true) == CGPoint(x: 105, y: 510), "held key")
        expect(aim([.notText]) == nil && aim([.unknown]) == CGPoint(x: 7, y: 7), "no text or no answer"); expect(aim([.field(CGRect(x: 200, y: 300, width: 400, height: 30))]) == CGPoint(x: 212, y: 315) && aim([.field(CGRect(x: 0, y: 0, width: 400, height: 30))]) == CGPoint(x: 7, y: 7), "field only")
        let desk = Caret.Desk(top: 900, screens: [CGRect(x: 0, y: 0, width: 1440, height: 900), CGRect(x: -1920, y: 0, width: 1920, height: 1080)])
        expect(Caret.slim(CGRect(x: 50, y: 0, width: 465, height: 23)).minX == 50 && Caret.slim(CGRect(x: 50, y: 0, width: 2, height: 23)).minX == 52, "whole line taken for a caret"); expect(Caret.onDesk(.zero, desk) == nil && Caret.onDesk(CGRect(x: 5000, y: 5, width: 0, height: 20), desk) == nil && Caret.onDesk(CGRect(x: -800, y: 100, width: 0, height: 20), desk) == CGRect(x: -800, y: 780, width: 0, height: 20), "screens")
        // VS Code is only asked when it will not switch to screen reader mode
        let fake = FileManager.default.temporaryDirectory.appendingPathComponent("setnhi-\(UUID().uuidString)"), resources = fake.appendingPathComponent("E.app/Contents/Resources/app"), user = fake.appendingPathComponent("Library/Application Support/Code/User")
        for d in [resources, user] { try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }; let editor = fake.appendingPathComponent("E.app"); expect(ElectronHelp.mayAsk(editor, home: fake), "plain Electron app not asked")
        try! Data(#"{"nameShort":"Code","dataFolderName":".vscode"}"#.utf8).write(to: resources.appendingPathComponent("product.json")); expect(!ElectronHelp.mayAsk(editor, home: fake), "VS Code asked without settings")
        for (text, ok) in [("{\n  \"editor.accessibilitySupport\": \"auto\"\n}", false), ("{\n  // \"editor.accessibilitySupport\": \"off\"\n}", false), ("{\n  \"editor.accessibilitySupport\": \"off\",\n}", true)] { try! Data(text.utf8).write(to: user.appendingPathComponent("settings.json")); expect(ElectronHelp.mayAsk(editor, home: fake) == ok, "VS Code setting \(text)") }
        // Focus: guards the corner with the shield, holds app news, lets own reminders through, tells afterwards
        let (fo, foSaid, _) = newsRobot(); run(fo, 1, cursor: mouse); fo.isFocusing = true; fo.onFoe = { _ in expect(false, "bug while focusing") }; fo.update(unread: [zalo], fresh: [zalo]); run(fo, 900, rate: 20)
        expect(fo.form == .shield && fo.position.x > screen.maxX - 90 && fo.position.y < 40, "not on guard: \(fo.form) \(fo.position)"); expect(!foSaid().contains { $0.contains("Zalo") }, "disturbs focus")
        fo.remind(.init(id: "note:9", app: "", count: nil, text: "họp")); run(fo, 30, rate: 20); expect(foSaid().contains { $0.contains("họp") }, "reminder lost in focus"); fo.onFoe = { _ in }; fo.isFocusing = false; run(fo, 60, rate: 20); expect(foSaid().contains { $0.contains("Zalo") }, "held news lost")
        // Lets a file be dropped on him
        let dr = robot(); run(dr, 1, cursor: still); dr.react(to: .dragStarted(files: true)); run(dr, 4, cursor: still); let stand = dr.position; run(dr, 1, cursor: CGPoint(x: stand.x, y: stand.y + 34)); expect(dr.isCarrying && dr.isTouching(CGPoint(x: stand.x, y: stand.y + 34)), "runs away from the file")
        // Servers
        let listing = "p10\ncnode\nn*:3000\nn[::1]:3000\np11\ncPython\nn127.0.0.1:8000\np12\ncCode Helper (Plugin)\nn127.0.0.1:4000\np13\ncnode\nn127.0.0.1:65299\n"
        expect(ServerWatcher.parse(listing).map(\.port) == [3000, 8000], "ports \(ServerWatcher.parse(listing))"); expect(ServerWatcher.name("/Users/a/my-app/backend", program: "node") == "my-app" && ServerWatcher.name("/", program: "node") == "node", "project name")
        let sw = ServerWatcher(); var told: [ServerWatcher.Event] = []; sw.onChange = { told += $1 }; let booth = ServerWatcher.Server(port: 3000, pid: 1, project: "shop"), game = ServerWatcher.Server(port: 3000, pid: 2, project: "blog")
        sw.compare([booth]); expect(told.isEmpty, "old servers are news"); sw.compare([]); sw.compare([ServerWatcher.Server(port: 3000, pid: 9, project: "shop")]); expect(told.isEmpty, "a restart is news")
        sw.compare([booth, game]); expect(told == [.started(game), .clash(port: 3000, names: ["blog", "shop"])], "clash \(told)"); told = []; sw.compare([game]); expect(told.isEmpty, "too hasty"); sw.compare([game]); expect(told == [.stopped(booth)], "stop \(told)")
        let clock0 = Date(); let live = ServerWatcher.scan(); print("dev servers running now: \(live?.map { "\($0.project):\($0.port)" } ?? ["scan failed"]) in \(Int(Date().timeIntervalSince(clock0) * 1000)) ms"); expect(live != nil, "lsof fails")
        // Dropped files: lighter pictures, zips, originals untouched, nothing overwritten
        let box = FileManager.default.temporaryDirectory.appendingPathComponent("setnhi-\(UUID().uuidString)"); try! FileManager.default.createDirectory(at: box.appendingPathComponent("tài liệu/con"), withIntermediateDirectories: true)
        let photo = box.appendingPathComponent("ảnh.jpg"), noteFile = box.appendingPathComponent("-ghi chú.txt"), other = box.appendingPathComponent("b.txt"), dir = box.appendingPathComponent("tài liệu")
        let c2 = CGContext(data: nil, width: 3000, height: 1500, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for i in 0..<4000 { c2.setFillColor(CGColor(red: .random(in: 0...1), green: .random(in: 0...1), blue: 0.5, alpha: 1)); c2.fill(CGRect(x: i * 37 % 3000, y: i * 91 % 1500, width: 60, height: 40)) }
        let d2 = CGImageDestinationCreateWithURL(photo as CFURL, "public.jpeg" as CFString, 1, nil)!; CGImageDestinationAddImage(d2, c2.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 1] as CFDictionary); CGImageDestinationFinalize(d2)
        let words = Data(String(repeating: "xin chào ", count: 5000).utf8); for f in [noteFile, other, dir.appendingPathComponent("con/x.txt")] { try! words.write(to: f) }
        let photoSize = FileHelper.size(photo), one = FileHelper.prepare([photo]), two = FileHelper.prepare([photo]), many = FileHelper.prepare([noteFile, other, dir]), single = FileHelper.prepare([dir])
        expect(one.made.first?.lastPathComponent == "ảnh-nhe.jpg" && one.after < one.before && two.made.first?.lastPathComponent == "ảnh-nhe-2.jpg", "pictures \(one) \(two)"); expect(FileHelper.size(photo) == photoSize && (try? Data(contentsOf: noteFile)) == words, "original changed")
        expect(many.made.count == 1 && many.problem == nil && many.after > 0 && many.after < many.before, "zip \(many)"); expect(single.made.first?.lastPathComponent == "tài liệu.zip", "folder zip \(single)"); expect(!FileHelper.prepare([box.appendingPathComponent("không có.txt")]).made.contains { _ in true }, "zip of nothing"); print(FileHelper.summary(one), "|", FileHelper.summary(many))
        // Badges
        let line = { (id: String, name: String, label: String) in "1:---{ \"CFBundleIdentifier\"=\"\(id)\", \"LSDisplayName\"=\"\(name)\", \"StatusLabel\"={ \"label\"=\"\(label)\" }, \"pid\"=1 }" }
        let watcher = BadgeWatcher(); var fresh: [[RobotBrain.News]] = []; watcher.onChange = { fresh.append($1) }
        let look = { (z: String, m: String) in watcher.compare(BadgeWatcher.parse(line("z", "Zalo", z) + "\n" + line("m", "Mail", m) + "\nrubbish")) }
        look("2", ""); expect(fresh.last == [], "old badges are not news")
        look("3", ""); expect(fresh.last?.map(\.app) == ["Zalo"], "3 after 2"); look("1", ""); expect(fresh.last == [], "reading is not news")
        look("1", "•"); expect(fresh.last?.first?.app == "Mail" && fresh.last?.first?.count == nil, "dot badge"); look("", ""); expect(watcher.unread.isEmpty, "cleared")
        let text = BadgeWatcher.listing(); expect(text != nil, "lsappinfo fails"); print("apps on this Mac with a badge entry:", BadgeWatcher.parse(text ?? "").count)
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }
}
