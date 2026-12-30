import Foundation

/// Behaviour of Sét Nhí: wanders, picks a form that suits what is going on, and brings news of
/// app notifications. No AppKit here; feed it the cursor and read back what to draw.
final class RobotBrain: Drawable {
    /// Unread news of one app, or a reminder with its own `text`.
    struct News: Equatable { var id: String; var app: String; var count: Int?; var text: String? = nil }

    // Output
    private(set) var position: CGPoint          // feet, in global screen points (y up)
    private(set) var lift: CGFloat = 0
    private(set) var squash: CGFloat = 1
    private(set) var lean: CGFloat = 0
    private(set) var turn: CGFloat = 1          // width multiplier while it spins into another form
    private(set) var charge: CGFloat = 0.35     // 0...1, how wildly the lightning crackles
    private(set) var form = RobotForm.spark
    private(set) var anim = RobotAnim.idle
    private(set) var frame = 0
    private(set) var direction = 0              // 0...15, 0 = towards the viewer, 4 = screen-right
    private(set) var facesLeft = false
    private(set) var thought = "Vừa khoác giáp"
    private(set) var isHeld = false
    private(set) var perch: Int?
    let fx = FX()

    // Settings
    var scale: CGFloat = 1
    var autoForms = true
    var areas: [CGRect] = []
    var screens: [CGRect] = []                  // what they are parts of
    /// Where the user types. `areas` already leaves them out; see keepClear.
    var fields: [Field] = []
    /// Running off a text field, shown faintly on the way.
    private(set) var isDodging = false
    var ledges: [Ledge] = [] { didSet { followLedge(from: oldValue) } }
    var hour = 12
    var onSay: (String) -> Void = { _ in }
    var onHush: () -> Void = {}                 // take the speech bubble away
    /// The user clicked while it was announcing something.
    var onOpen: (String) -> Void = { _ in }
    /// Lets a bug in now and then.
    var autoFoes = true
    var onFoe: (Foe) -> Void = { _ in }
    /// Asked when it is time for a bug. True when something else came instead.
    var onFoeTime: () -> Bool = { false }
    var onWin: () -> Void = {}
    /// Fires from his weapon at a point on the screen: from, to, big.
    var onShot: (CGPoint, CGPoint, Bool) -> Void = { _, _, _ in }
    /// The user wants to concentrate: he stands guard, keeps quiet and holds back app news.
    var isFocusing = false {
        didSet {
            guard isFocusing != oldValue else { return }
            formUntil = now
            nextStep = 0
            atPost = false
            if isFocusing { leaveScene(); foe?.flee(); wish = nil }
        }
    }
    private var atPost = false
    private var shootingUntil = -10.0
    private var lastShot = -10.0
    private var shots = 0                       // in one go

    private(set) var isTransforming = false
    /// The form he is about to take.
    var upcoming: RobotForm? { change?.to }
    private(set) var announcing: News?
    private(set) var isAsleep = false

    private var now = 0.0
    private var clock = 0.0
    private var velocity = CGVector.zero
    private var goal: CGPoint?
    private var speed: CGFloat = 0
    private var arrival: Arrival?
    private var isThrown = false
    private var squashVelocity: CGFloat = 0
    private var nextStep = 2.5
    private var formUntil = 12.0
    private var recent: [RobotForm] = []
    private var actLeft = 0
    private var actAnim = RobotAnim.act
    private var change: (to: RobotForm, time: Double, then: Arrival?)?
    private var grip = CGVector.zero
    private var handVelocity = CGVector.zero
    private var cursor = CGPoint.zero
    private var sparkAt = 0.0

    // What the user is up to
    private var lastActivity = 0.0
    private var typingUntil = -10.0
    private var typedKeys = 0
    private(set) var isCarrying = false
    private var wish: (form: RobotForm, line: String?, until: Double)?
    private var suggestedAt = -100.0
    private var lowBattery = false

    // Notifications
    private var queue: [News] = []
    private var unread: [String: (news: News, remindAt: Double, times: Int)] = [:]
    private var announceUntil = 0.0
    private var snoozed: [(news: News, at: Double)] = []

    /// A scene with a pet is running; its director decides what happens.
    private(set) var inScene = false { didSet { if !inScene { push = .zero; hearts = nil } } }
    var hearts: Hearts?
    private var push = CGVector.zero
    private var dodgedAt = -100.0
    /// Switched off on purpose, so that pets can be touched.
    var isInsulated = false

    // The fight
    private(set) var foe: Foe?
    private var foeUntil = 0.0
    private var nextFoe = Double.random(in: 180...360)
    private var isStriking = false              // the current special move is aimed at the bug
    private var strikes = 0                     // since the last change of form

    private enum Arrival { case act, ring, climb(Int), rest, cheer }

    init(position: CGPoint) { self.position = position; cursor = position }

    var isTyping: Bool { now < typingUntil }
    private var isActing: Bool { actLeft > 0 }
    /// True while something moves smoothly; otherwise a slow tick is enough.
    var isLively: Bool {
        goal != nil || foe != nil || inScene || isHeld || isThrown || isTransforming || isActing || isCarrying || !fx.particles.isEmpty
            || abs(squash - 1) > 0.004 || abs(squashVelocity) > 0.05 || abs(lean) > 0.003
    }
    private var isFree: Bool { !isHeld && !isThrown && !isTransforming && !isActing && !isCarrying }
    private var unit: CGFloat { max(scale, 0.6) }

    func place(at point: CGPoint) { position = point; perch = nil }

    // MARK: Scenes with the pets

    var isMoving: Bool { goal != nil || (isThrown && hypot(velocity.dx, velocity.dy) > 150) }
    /// Touching him now would hurt.
    var isLive: Bool { !isAsleep && !isInsulated && !inScene && (isMoving || (isHeld && hypot(handVelocity.dx, handVelocity.dy) > 120)) }
    var canPlay: Bool { isFree && !inScene && !isAsleep && !isFocusing && foe == nil && perch == nil && !isNeeded }
    var isThrownAway: Bool { isThrown }
    /// Something the user is waiting for; not even a fight comes before it.
    var isUrgent: Bool { announcing != nil || queue.contains { $0.text != nil || !isFocusing } || isCarrying || now < shootingUntil || isFocusing }
    /// Something more important than playing.
    var isNeeded: Bool { announcing != nil || queue.contains { $0.text != nil || !isFocusing } || wish != nil || isCarrying || foe != nil || now < shootingUntil || isFocusing }
    var playground: CGRect? { area(near: position) }

    func enterScene(as next: RobotForm) {
        wake()
        halt()
        change = nil
        isTransforming = false
        turn = 1
        lift = 0
        actLeft = 0
        isThrown = false
        perch = nil
        inScene = true
        if form != next { transform(to: next, then: nil) }
    }

    func leaveScene() {
        isInsulated = false
        guard inScene else { return }
        inScene = false
        lift = 0
        halt()
        play(.idle)
        nextStep = .random(in: 2...4)
        formUntil = now + 12
    }

    func run(to point: CGPoint, speed: CGFloat) { go(to: point, speed: speed, then: nil) }
    func stand() { halt(); if anim != .idle { play(.idle) } }

    /// Repeats an animation on the spot until told otherwise.
    func pose(_ next: RobotAnim, facingLeft: Bool, at point: CGPoint? = nil, lift height: CGFloat = 0) {
        if goal != nil { halt() }
        if let point { position = Clearing.beside(point, fields: fields, areas: areas, scale: scale) }
        lift = height
        facesLeft = facingLeft
        // The warriors have no dance of their own.
        play(next == .dance && form != .spark ? .act : next)
    }

    func change(to next: RobotForm) { if form != next, !isTransforming { transform(to: next, then: nil) } }

    /// Thrown off by a pet.
    func launch(_ impulse: CGVector) {
        leaveScene()
        velocity = impulse
        isThrown = true
        squashVelocity = -5
    }

    func shove(_ impulse: CGVector) {
        push = impulse
        lean = min(max(-impulse.dx / 1_400, -0.6), 0.6)
    }

    func jolt(_ impulse: CGFloat) { squashVelocity += impulse }

    /// His static electricity just hit somebody.
    func discharge() {
        charge = 1
        crackle(7)
        squashVelocity = 2.5
    }

    func speak(_ lines: [String]) { say(lines.randomElement()!) }

    // MARK: Input from the user

    func isTouching(_ point: CGPoint) -> Bool {
        let x = (point.x - position.x) / max(46 * scale, 20), y = (point.y - position.y - lift - 34 * scale) / max(44 * scale, 20)
        return x * x + y * y < 1
    }

    func poke() {
        guard !isHeld, !isTransforming else { return }
        wake()
        leaveScene()
        if let news = announcing {
            if news.text == nil { onOpen(news.id) }
            finishNews(seen: true)
            say(news.text == nil ? "Mở \(news.app) liền!" : "Rõ! Nhớ làm nha")
            return
        }
        // Being clicked is an invitation to show off.
        halt()
        transform(to: pick(excludingBase: true), then: .act)
    }

    func pickUp() {
        guard !isHeld else { return }
        wake()
        leaveScene()
        halt()
        change = nil
        isTransforming = false
        turn = 1
        actLeft = 0
        isThrown = false
        isCarrying = false
        isStriking = false
        perch = nil
        isHeld = true
        grip = CGVector(dx: position.x - cursor.x, dy: position.y + lift + 78 * scale - cursor.y)
        lift = 0
        handVelocity = .zero
        squashVelocity = 4
        play(form == .spark ? .held : .move)
        direction = 0
        thought = "Đang bị xách đi"
        if Int.random(in: 0..<3) == 0 { say(["Ơ ơ, chân đâu rồi?", "Cẩn thận, hàng dễ vỡ!", "Đi thang máy à?"].randomElement()!) }
    }

    func letGo() {
        guard isHeld else { return }
        isHeld = false
        nextStep = .random(in: 6...11)          // stays a while where it was put
        atPost = true
        let v = hypot(handVelocity.dx, handVelocity.dy)
        if v > 1_200 {
            let k = min(1, 2_400 / v)
            velocity = CGVector(dx: handVelocity.dx * k, dy: handVelocity.dy * k)
            isThrown = true
            thought = "Đang bay"
            say(["Bay lên nào!", "Aaaaa!", "Kích hoạt động cơ!"].randomElement()!)
        } else {
            squashVelocity = -4
            play(.idle)
            thought = "Ngắm chỗ mới"
        }
    }

    /// Button in the control panel.
    func become(_ next: RobotForm) {
        guard !isHeld else { return }
        wake()
        leaveScene()
        halt()
        isThrown = false
        actLeft = 0
        if next == form { act() } else { transform(to: next, then: .act) }
        formUntil = now + 60
    }

    func becomeAny() { become(pick(excludingBase: true)) }

    func greet() { say("Chiến binh Sét Nhí có mặt!"); crackle(6); squashVelocity = 3 }

    // MARK: Input from the machine

    func react(to event: Happening) {
        lastActivity = now
        switch event {
        case .keys(let count):
            typedKeys = isTyping ? typedKeys + count : count
            typingUntil = now + 2
            return
        case .dragStarted(let files):
            guard files, isFree, announcing == nil else { return }
            leaveScene()
            wake()
            halt()
            perch = nil
            isCarrying = true
            thought = "Dùng phép nâng file giúp bạn"
            if form == .mage { return }
            transform(to: .mage, then: nil)
        case .dragEnded:
            guard isCarrying else { return }
            isCarrying = false
            halt()
            if !isTransforming { act() }
            say(["File hạ cánh an toàn!", "Thả đúng chỗ ghê"].randomElement()!)
        case .appOpened(let kind, let name):
            switch kind {
            case .music: suggest(.drums, "\(name) lên nhạc, mình lên trống!")
            case .game: suggest(.sword, "Vào \(name) chiến thôi!")
            case .code: suggest(.drill, "Khoan bug với \(name)!")
            case .browser: suggest(.pilot, "Bay một vòng internet!")
            case .chat: suggest(.bow, "Bắn tin đi nào!")
            case .art: suggest(.mage, "Phép màu sáng tạo!")
            case .office: suggest(.shield, "Bạn làm đi, mình canh cho")
            case .other: break
            }
        case .scrolledWildly: suggest(.spear, "Cuộn nhanh thế, đua không?")
        case .busyMachine: suggest(.fire, "Máy nóng như lửa luôn!", every: 0)
        case .batteryLow: lowBattery = true; suggest(.turtle, "Pin yếu rồi, cắm sạc đi bạn!", every: 0)
        case .pluggedIn:
            lowBattery = false
            wake()
            charge = 1
            crackle(9)
            squashVelocity = 5
            say("Điện! Ngon quá!")
        case .wokeUp: suggest(.pilot, "Dậy rồi, cất cánh!", every: 0)
        case .diskAdded: suggest(.hammer, "Ổ đĩa mới hả, để mình đóng cọc")
        case .unplugged, .diskRemoved, .copied, .appClosed: break
        }
    }

    private func suggest(_ next: RobotForm, _ line: String?, every gap: Double = 25) {
        guard !isFocusing, now - suggestedAt >= gap else { return }
        suggestedAt = now
        wish = (next, line, now + 20)
    }

    // MARK: Notifications

    /// Latest unread apps. `fresh` are those that just got something new.
    func update(unread list: [News], fresh: [News]) {
        for id in unread.keys where !list.contains(where: { $0.id == id }) {
            unread[id] = nil
            queue.removeAll { $0.id == id }
            if announcing?.id == id { finishNews(seen: true); say("Xem rồi hả, tốt lắm!") }
        }
        for news in list {
            if unread[news.id] == nil { unread[news.id] = (news, now + 300, 0) } else { unread[news.id]?.news = news }
        }
        for news in fresh {
            unread[news.id] = (news, now + 300, 0)
            queue.removeAll { $0.id == news.id }
            queue.append(news)
        }
    }

    /// App news only; reminders the user asked for stay.
    func forgetNews() {
        queue.removeAll { $0.text == nil }
        unread = [:]
        if announcing?.text == nil { announcing = nil }
    }

    /// A reminder set by the user.
    func remind(_ note: News) { queue.append(note) }

    private func deliverNews() {
        if queue.isEmpty, announcing == nil, !isFocusing, let due = unread.values.first(where: { now >= $0.remindAt }) {
            // Still unread: remind twice more, then let it be.
            queue.append(due.news)
            unread[due.news.id]?.times += 1
            unread[due.news.id]?.remindAt = due.times >= 1 ? .infinity : now + 900
        }
        if let due = snoozed.firstIndex(where: { now >= $0.at }) { queue.append(snoozed.remove(at: due).news) }
        // Reminders wait for the user to come back to the computer.
        let isAway = now - lastActivity > 90
        guard announcing == nil, isFree, !inScene, let next = queue.firstIndex(where: { $0.text == nil ? !isFocusing : !isAway }) else { return }
        let news = queue.remove(at: next)
        wake()
        halt()
        perch = nil
        announcing = news
        announceUntil = now + 16
        thought = news.text == nil ? "Báo tin từ \(news.app)" : "Nhắc bạn một việc"
        charge = 1
        if form == .herald { hurry() } else { transform(to: .herald, then: .ring) }
    }

    /// Runs up to the cursor, unless the user is typing: then it rings from where it is.
    private func hurry() {
        guard let area = area(near: cursor), !isTyping else { return ring() }
        let side: CGFloat = position.x < cursor.x ? -1 : 1
        var spot = clamp(CGPoint(x: cursor.x + side * 120 * unit, y: cursor.y - 60 * unit), to: area)
        if abs(spot.x - cursor.x) < 70 * unit { spot = clamp(CGPoint(x: cursor.x - side * 120 * unit, y: spot.y), to: area) }
        if distance(spot) < 40 { return ring() }
        go(to: spot, speed: 760 * unit, then: .ring)
    }

    private func ring() {
        guard let news = announcing else { return }
        actAnim = .act
        actLeft = 3
        play(.act)
        if let text = news.text { return say("Tò te tí! \(text)") }
        let isReminder = (unread[news.id]?.times ?? 0) > 0
        let amount = news.count.map { "\($0) thông báo" } ?? "thông báo mới"
        say(isReminder ? "Nhắc lại nè: \(news.app) còn \(amount) chưa xem" : "Tò te tí! \(news.app) có \(amount). Bấm mình để mở")
    }

    private func finishNews(seen: Bool) {
        if let id = announcing?.id, seen { unread[id]?.remindAt = .infinity }
        // A missed reminder is repeated once.
        if !seen, let note = announcing, note.text != nil, note.id.hasPrefix("note:") {
            snoozed.append((News(id: "again:" + note.id, app: "", count: nil, text: note.text), now + 120))
        }
        announcing = nil
        formUntil = now + 4
        nextStep = 3
    }

    /// A light remark, e.g. about a server, in a form that fits.
    func mention(_ text: String, as form: RobotForm) { suggest(form, text, every: 0) }

    // MARK: Shooting at deleted text

    func shoot(at target: CGPoint, big: Bool) {
        lastActivity = now
        if isAsleep { wake() }
        shots = now - shootingUntil < 0 ? shots + 1 : 1
        shootingUntil = now + 1.4
        // A held key repeats up to 90 times a second.
        guard big || now - lastShot >= 0.065 else { return }
        lastShot = now
        leaveScene()
        let gunners: [RobotForm] = [.cannon, .bow, .mage]
        if isFree, announcing == nil, foe == nil {
            if goal != nil { halt(); play(.idle) }
            if !gunners.contains(form) { formUntil = now + 20; transform(to: .cannon, then: nil) }
        }
        if !isTransforming, !isHeld { facesLeft = target.x < position.x }
        if gunners.contains(form), !isTransforming, !isHeld, !isThrown, !isStriking, announcing == nil {
            if !isActing { actAnim = .act; actLeft = 1; anim = .idle; play(.act); clock = 4 }
            squashVelocity = big ? -5 : -2.5
        }
        charge = 1
        thought = "Đang bắn chữ"
        let side: CGFloat = target.x < position.x ? -1 : 1
        onShot(CGPoint(x: position.x + side * 26 * scale, y: position.y + lift + 52 * scale), target, big)
        if shots == 25 || (big && Int.random(in: 0..<8) == 0) { say(["Xả đạn!", "Quét sạch!", "Không chừa chữ nào!", "Đoạn này viết lại hả?"].randomElement()!) }
    }

    // MARK: The fight

    func releaseFoe() {
        guard foe == nil, !isFocusing, let home = area(near: position) else { return }
        leaveScene()
        wake()
        let foe = Foe(area: home, scale: scale, awayFrom: position)
        self.foe = foe
        foeUntil = now + 75
        strikes = 1                             // starts by changing into a fighter
        perch = nil
        if goal != nil, isFree { halt(); play(.idle) }
        onFoe(foe)
        say(["Bug kìa! Để mình xử!", "Có biến! Biến hình!", "Đứng lại, con bọ kia!"].randomElement()!)
    }

    private func maybeReleaseFoe(dt: Double) {
        guard autoFoes, !isFocusing, !inScene, foe == nil, isFree, announcing == nil, !isAsleep, now - lastActivity < 60, now > typingUntil + 20 else { return }
        nextFoe -= dt
        guard nextFoe <= 0 else { return }
        if onFoeTime() { nextFoe = .random(in: 240...480) } else { releaseFoe() }
    }

    private func watchFoe(dt: Double) {
        guard let foe else { return }
        foe.tick(dt: dt, threat: position)
        if foe.isAlive, now > foeUntil { foe.flee() }
        guard foe.mood == .gone else { return }
        let won = foe.hits <= 0
        self.foe = nil
        isStriking = false
        nextFoe = .random(in: 240...480)
        formUntil = now + 15
        guard won else { thought = "Để sổng mất bug"; return }
        onWin()
        if isFree, announcing == nil { transform(to: .spark, then: .cheer) }
    }

    /// Runs up to the bug, uses the special move, then comes back as another warrior.
    private func fight(_ foe: Foe) {
        thought = "Đang đánh bug"
        if strikes > 0 {
            strikes = 0
            let fighters = RobotForm.transformations.filter { $0 != .herald && $0 != form }
            return transform(to: fighters.filter { !recent.contains($0) }.randomElement() ?? .sword, then: nil)
        }
        let reach = form.reach * unit, dx = foe.position.x - position.x
        if distance(foe.position) <= reach * 1.12, abs(dx) > 18 * unit {
            halt()
            facesLeft = dx < 0
            actAnim = .act
            actLeft = 1
            isStriking = true
            anim = .idle
            play(.act)
            charge = 1
            return
        }
        guard let home = area(near: position) else { return }
        // Beside the bug, on this side of it unless the screen ends there.
        let side: CGFloat = dx > 0 ? -1 : 1
        var spot = CGPoint(x: foe.position.x + side * reach * 0.85, y: foe.position.y)
        if spot.x < home.minX || spot.x > home.maxX { spot.x = foe.position.x - side * reach * 0.85 }
        go(to: clamp(spot, to: home), speed: max(330, form.speed.upperBound) * unit, then: nil)
    }

    private func land() {
        isStriking = false
        strikes += 1
        guard let foe, foe.isAlive else { return }
        if distance(foe.position) < form.reach * unit * 1.9 { foe.strike(from: position.x < foe.position.x ? -1 : 1) } else { say("Hụt!") }
    }

    // MARK: Choosing

    /// Weighs the forms by what is going on and what it has been lately.
    private func pick(excludingBase: Bool = false) -> RobotForm {
        let night = hour >= 21 || hour < 5
        var options: [(form: RobotForm, weight: Double)] = []
        for candidate in RobotForm.allCases where candidate != form && !(excludingBase && candidate == .spark) {
            var score = 1.0
            switch candidate {
            case .spark: score = 2.5
            case .herald: score = 0.3            // kept for news
            case .ninja: score = night ? 2.4 : ledges.isEmpty ? 0.8 : 1.4
            case .turtle: score = lowBattery ? 4 : 0.8
            case .pilot, .spear: score = isTyping || lowBattery ? 0.1 : 1.1
            case .drums: score = night ? 0.3 : 1
            default: break
            }
            if recent.contains(candidate) { score *= 0.15 }
            options.append((candidate, score))
        }
        var ticket = Double.random(in: 0..<options.reduce(0) { $0 + $1.weight })
        for option in options {
            ticket -= option.weight
            if ticket < 0 { return option.form }
        }
        return .sword
    }

    private func decide(dt: Double) {
        if let wish {
            self.wish = nil
            if now < wish.until {
                if let line = wish.line { say(line) }
                formUntil = now + 45
                perch = nil
                if wish.form == form { act() } else { transform(to: wish.form, then: .act) }
                return
            }
        }
        if now - lastActivity > 150, !isAsleep, perch == nil {
            if form == .spark { isAsleep = true; play(.sleep); thought = "Ngủ vì bạn đi vắng" } else { transform(to: .spark, then: nil) }
            return
        }
        guard !isAsleep else { return }
        if isFocusing {
            // Shield up in the corner, out of the way.
            if form != .shield { return transform(to: .shield, then: nil) }
            guard !atPost, let home = area(near: position) else { thought = "Đang canh cho bạn tập trung"; return }
            atPost = true
            thought = "Vào vị trí canh gác"
            go(to: CGPoint(x: home.maxX, y: home.minY), speed: 260 * unit, then: nil)
            return
        }
        if autoForms, now > formUntil { return transform(to: pick(), then: Bool.random() ? .act : nil) }
        nextStep -= dt
        guard nextStep <= 0, let home = area(near: position) else { return }
        nextStep = .random(in: 1.5...4.5)
        if let perch, let ledge = ledges.first(where: { $0.id == perch }) {
            // Paces the window edge, then hops down.
            if Int.random(in: 0..<4) == 0 { self.perch = nil; go(to: anywhere(in: home), speed: pace, then: nil); thought = "Xuống đất thôi" }
            else { go(to: CGPoint(x: .random(in: ledge.from + 30...max(ledge.from + 31, ledge.to - 30)), y: ledge.y), speed: pace, then: nil) }
            return
        }
        // Keeps out of the way while the user types right here.
        if isTyping, distance(cursor) < 220 * unit {
            thought = "Tránh chỗ cho bạn gõ"
            return go(to: farthestCorner(of: home), speed: max(pace, 200 * unit), then: .rest)
        }
        switch Int.random(in: 0..<10) {
        case 0..<2 where !isTyping: act(); if Int.random(in: 0..<2) == 0 { say(form.lines.randomElement()!) }
        case 2..<5 where form == .ninja && !ledges.isEmpty:
            let ledge = ledges.randomElement()!
            let x = min(max(position.x, ledge.from + 40 * scale), ledge.to - 40 * scale)
            thought = "Phi thân lên cửa sổ"
            go(to: CGPoint(x: x, y: max(home.minY, ledge.y - 160 * scale)), speed: pace, then: .climb(ledge.id))
        case 2: thought = "Đứng nạp điện"; crackle(3); charge = 0.8; nextStep = .random(in: 3...6)
        default:
            thought = form.flies ? "Đang bay lượn" : form == .spark ? "Đang đi dạo" : "Đi tuần với bộ giáp \(form.title)"
            go(to: anywhere(in: home), speed: pace, then: nil)
        }
    }

    private var pace: CGFloat { CGFloat(Double.random(in: form.speed)) * unit * (lowBattery ? 0.6 : 1) }

    // MARK: Doing

    private func say(_ text: String) { onSay(text) }

    private func wake() {
        lastActivity = now
        guard isAsleep else { return }
        isAsleep = false
        play(.idle)
        squashVelocity = 4
        thought = "Vừa tỉnh giấc"
    }

    private func play(_ next: RobotAnim) {
        guard anim != next else { return }
        anim = next
        clock = 0
        frame = 0
    }

    private func halt() {
        goal = nil
        arrival = nil
        velocity = .zero
        if anim == .move { play(.idle) }
    }

    private func act() {
        halt()
        actAnim = form == .spark && Bool.random() ? .dance : .act
        actLeft = form.actLoops
        play(actAnim)
        clock = 0
        charge = max(charge, 0.7)
        thought = form == .spark ? "Đang quẩy" : "Tung chiêu \(form.title)"
    }

    private func transform(to next: RobotForm, then: Arrival?) {
        halt()
        actLeft = 0
        isTransforming = true
        change = (next, 0, then)
        charge = 1
        thought = next == .spark ? "Trở về dạng gốc" : "Biến hình: \(next.title)"
        play(.idle)
    }

    private func go(to point: CGPoint, speed: CGFloat, then: Arrival?) {
        goal = point
        self.speed = speed
        arrival = then
    }

    private func arrive() {
        let next = arrival
        halt()
        play(.idle)
        follow(next)
    }

    private func follow(_ next: Arrival?) {
        switch next {
        case .act: act()
        case .ring: announcing == nil ? act() : (form == .herald && distance(cursor) > 260 * unit && !isTyping ? hurry() : ring())
        case .climb(let id):
            guard let ledge = ledges.first(where: { $0.id == id }), form == .ninja else { return }
            perch = id
            go(to: CGPoint(x: min(max(position.x, ledge.from), ledge.to), y: ledge.y), speed: 150 * unit, then: .rest)
        case .cheer:
            actAnim = .dance
            actLeft = 2
            play(.dance)
            thought = "Ăn mừng chiến thắng"
        case .rest: nextStep = .random(in: 3...7)
        case nil: break
        }
    }

    private func followLedge(from old: [Ledge]) {
        guard let perch, !isHeld else { return }
        guard let ledge = ledges.first(where: { $0.id == perch }) else {
            self.perch = nil
            guard let home = area(near: position), isFree else { return }
            halt()
            go(to: clamp(CGPoint(x: position.x, y: position.y - 160 * scale), to: home), speed: 700 * unit, then: .rest)
            say("Ơ, cửa sổ đâu rồi?")
            return
        }
        // Rides along when the window is moved; still climbing is left alone.
        if let before = old.first(where: { $0.id == perch }), before != ledge, abs(position.y - before.y) < 2 {
            position.x = min(max(position.x + ledge.windowX - before.windowX, ledge.from), ledge.to)
            position.y = ledge.y
            halt()
        }
    }

    // MARK: Places

    private func usable(_ a: CGRect) -> CGRect {
        Clearing.feet(in: a, scale: scale)
    }

    private func area(near p: CGPoint) -> CGRect? {
        func gap(_ r: CGRect) -> CGFloat { hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY)) }
        return areas.map(usable).min { gap($0) < gap($1) }
    }

    /// Whether he covers a text field right now.
    var isInTheWay: Bool { !isHeld && Clearing.isCovering(fields, at: position, areas: areas, scale: scale) }

    /// The same, or cut off by them, such as in a narrow gap.
    var isMisplaced: Bool { !isHeld && perch == nil && Clearing.exit(from: position, fields: fields, areas: areas, scale: scale, screens: screens, slack: 24 * unit) != nil }

    /// Call after everything that moves him: he never stays on a text field.
    func keepClear(dt: Double) {
        guard !fields.isEmpty, !isHeld, let out = Clearing.exit(from: position, fields: fields, areas: areas, scale: scale, screens: inScene || perch != nil ? [] : screens) else { isDodging = false; return }
        let d = distance(out)
        isDodging = d > 24 * unit
        // Faster than he walks, but not so fast that he seems to vanish.
        let step = min(1, 1_500 * unit * CGFloat(dt) / max(d, 1))
        position = CGPoint(x: position.x + (out.x - position.x) * step, y: position.y + (out.y - position.y) * step)
        perch = nil
        if let g = goal, Clearing.isCovering(fields, at: g, areas: areas, scale: scale) { goal = nil; if !inScene { halt() } }
        guard isDodging, !inScene, now - dodgedAt > 12 else { return }
        dodgedAt = now
        thought = "Né chỗ bạn gõ"
        say(["Né né, chỗ gõ chữ!", "Xin lỗi, đứng nhầm chỗ!", "Nhường đường cho bàn phím!"].randomElement()!)
    }

    private func clamp(_ p: CGPoint, to r: CGRect) -> CGPoint { CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY)) }
    private func distance(_ p: CGPoint) -> CGFloat { hypot(p.x - position.x, p.y - position.y) }

    private func anywhere(in home: CGRect) -> CGPoint {
        // Flying forms use the whole screen, the others mostly the lower part.
        let top = form.flies ? home.maxY : home.minY + home.height * 0.55
        var spot = position
        for _ in 0..<4 {
            spot = CGPoint(x: .random(in: home.minX...home.maxX), y: .random(in: home.minY...max(home.minY, top)))
            if hypot(spot.x - cursor.x, spot.y - cursor.y) > 170 * unit, distance(spot) > 90 * unit { break }
        }
        return spot
    }

    private func farthestCorner(of r: CGRect) -> CGPoint {
        CGPoint(x: cursor.x > r.midX ? r.minX : r.maxX, y: cursor.y > r.midY ? r.minY : r.maxY - r.height * 0.3)
    }

    // MARK: Tick

    func tick(dt raw: Double, cursor mouse: CGPoint) {
        let dt = min(max(raw, 0), 0.1), step = CGFloat(dt), before = cursor
        guard dt > 0 else { return }
        now += dt
        cursor = mouse
        if hypot(mouse.x - before.x, mouse.y - before.y) > 2 { wake() }
        charge += ((isInsulated ? 0 : isAsleep ? 0.06 : announcing != nil ? 0.9 : 0.35) - charge) * CGFloat(1 - exp(-dt * 1.2))
        fx.tick(dt: dt)
        watchFoe(dt: dt)
        maybeReleaseFoe(dt: dt)

        if isHeld { hang(dt: dt, from: before) }
        else if isTransforming { morph(dt: dt) }
        else if isThrown { fly(step) }
        else {
            if isCarrying { chaseDrag() }
            deliverNews()
            if announcing != nil, now > announceUntil, isFree { finishNews(seen: false) }
            // Something came up: no need to finish the walk first.
            if wish != nil, goal != nil, !inScene, announcing == nil, isFree { halt(); play(.idle) }
            // The bug keeps moving, so aim again on every tick.
            if let foe, foe.isAlive, isFree, announcing == nil { fight(foe) }
            if goal != nil { travel(step) }
            else if foe == nil, !inScene, isFree, announcing == nil, now > shootingUntil { decide(dt: dt) }
        }

        if push != .zero {
            position.x += push.dx * step
            position.y += push.dy * step
            let drag = CGFloat(exp(-dt * 5))
            push = hypot(push.dx, push.dy) < 20 ? .zero : CGVector(dx: push.dx * drag, dy: push.dy * drag)
            if let home = area(near: position) { position = clamp(position, to: home) }
        }

        // Springs
        let pull = -260 * (squash - 1) - 17 * squashVelocity
        squashVelocity += pull * step
        squash = min(max(squash + squashVelocity * step, 0.7), 1.3)
        let wanted = isHeld ? min(max(-handVelocity.dx / 2_600, -0.5), 0.5) : isThrown ? min(max(-velocity.dx / 3_000, -0.5), 0.5) : 0
        lean += (wanted - lean) * CGFloat(1 - exp(-dt * 10))
        advance(dt)
        trail()
    }

    private func advance(_ dt: Double) {
        let count = anim.frames(form)
        clock += dt * anim.fps(form)
        if isActing, clock >= Double(count) {
            clock -= Double(count)
            actLeft -= 1
            if actLeft == 0 { play(.idle); nextStep = max(nextStep, 1.2) }
        }
        frame = Int(clock) % anim.frames(form)
        if isStriking { if !isActing { isStriking = false } else if frame >= 9 { land() } }
    }

    private func hang(dt: Double, from before: CGPoint) {
        let blend = CGFloat(1 - exp(-dt * 18)), step = CGFloat(dt)
        handVelocity.dx += ((cursor.x - before.x) / step - handVelocity.dx) * blend
        handVelocity.dy += ((cursor.y - before.y) / step - handVelocity.dy) * blend
        let fade = CGFloat(exp(-dt * 14)), length = 78 * scale
        grip.dx *= fade
        grip.dy *= fade
        position = CGPoint(x: cursor.x + grip.dx + sin(lean) * length, y: cursor.y + grip.dy - cos(lean) * length)
    }

    /// Glides after a throw and bounces off the screen edges.
    private func fly(_ step: CGFloat) {
        position.x += velocity.dx * step
        position.y += velocity.dy * step
        if let home = area(near: position) {
            let inside = clamp(position, to: home)
            if inside.x != position.x { velocity.dx *= -0.7; bump() }
            if inside.y != position.y { velocity.dy *= -0.7; bump() }
            position = inside
        }
        let drag = exp(-step * 1.7)
        velocity.dx *= drag
        velocity.dy *= drag
        if hypot(velocity.dx, velocity.dy) < 70 { isThrown = false; halt(); play(.idle); squashVelocity = -3; nextStep = 2 }
    }

    private func bump() { squashVelocity = -5; charge = 1; crackle(4) }

    private static let morphLength = 0.62

    private func morph(dt: Double) {
        guard var c = change else { isTransforming = false; return }
        let half = Self.morphLength / 2, wasEarly = c.time < half
        c.time += dt
        change = c
        let p = CGFloat(min(c.time / Self.morphLength, 1))
        turn = max(0.04, abs(cos(p * .pi * 3)))  // three half turns; edge-on at the swap
        lift = sin(p * .pi) * 26 * scale
        if wasEarly, c.time >= half {
            form = c.to
            clock = 0
            frame = 0
            recent = (recent + [form]).suffix(5)
            crackle(10)
        }
        if c.time >= Self.morphLength {
            change = nil
            isTransforming = false
            turn = 1
            lift = 0
            squashVelocity = -5
            formUntil = max(formUntil, now + (form == .spark ? .random(in: 14...28) : .random(in: 28...55)))
            nextStep = .random(in: 0.8...2)
            follow(c.then)
        }
    }

    private func chaseDrag() {
        // Stands still when the file comes close, so that it can be dropped on him.
        guard distance(cursor) > 175 * unit else { if goal != nil { halt(); play(.idle) }; return }
        let side: CGFloat = position.x < cursor.x ? -1 : 1
        let spot = CGPoint(x: cursor.x + side * 95 * unit, y: cursor.y - 50 * unit)
        if distance(spot) > 30 * unit { goal = spot; speed = min(900, 160 + distance(spot) * 3) * unit; arrival = nil }
    }

    private func travel(_ step: CGFloat) {
        guard let goal else { return }
        let dx = goal.x - position.x, dy = goal.y - position.y, d = hypot(dx, dy)
        // Eases in and out.
        let wanted = min(speed, max(40 * unit, d * 4)), current = hypot(velocity.dx, velocity.dy)
        let v = current + (wanted - current) * (1 - exp(-step * 5))
        if d <= max(v * step, 1.5) { position = goal; arrive(); return }
        velocity = CGVector(dx: dx / d * v, dy: dy / d * v)
        position.x += velocity.dx * step
        position.y += velocity.dy * step
        play(.move)
        let angle = atan2(dx, -dy)              // 0 = down the screen, towards the viewer
        direction = (Int((angle / (.pi / 8)).rounded()) + 16) % 16
        if abs(dx) > 4 { facesLeft = dx < 0 }
    }

    private func trail() {
        guard now >= sparkAt, !isAsleep else { return }
        let fast = goal != nil && speed > 350 * unit
        sparkAt = now + (fast ? 0.09 : 2.2 + .random(in: 0...2))
        let spot = CGPoint(x: position.x + .random(in: -16...16) * scale, y: position.y + 30 * scale)
        if fast { fx.emit(form.flies ? .sparkle : .dust, at: CGPoint(x: spot.x, y: position.y + (form.flies ? 26 : 5) * scale), life: 0.5, size: 13 * unit, grow: 1.4) }
        else if goal != nil { fx.emit(.sparkle, at: spot, velocity: CGVector(dx: 0, dy: 20), life: 0.6, size: 10 * unit) }
    }

    private func crackle(_ count: Int) {
        let middle = CGPoint(x: position.x, y: position.y + lift + 40 * scale)
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * .pi + .random(in: -0.3...0.3), v = Double.random(in: 90...190) * unit
            fx.emit(i % 3 == 2 ? .sparkle : .bolt, at: middle, velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v), gravity: 160 * unit,
                    life: .random(in: 0.45...0.8), size: .random(in: 13...21) * unit, angle: .random(in: -0.5...0.5), spin: .random(in: -4...4))
        }
    }
}

extension RobotBrain {
    var cell: SpriteCell {
        let turned = anim == .move
        return SpriteCell(sheet: "bot_\(form.rawValue)_\(anim.rawValue)", frames: anim.frames(form), rows: anim.rows,
                          row: turned ? (direction > 8 ? 16 - direction : direction) : 0, frame: frame, mirrored: turned ? direction > 8 : facesLeft)
    }
}
