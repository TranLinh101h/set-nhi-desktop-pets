import AppKit
import ServiceManagement
import SwiftUI

@main
@MainActor
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private lazy var popover = ControlPopover(settings: settings)
    private let brain = RobotBrain(position: .zero)
    private let panel = RobotPanel()
    private let watcher = SystemWatcher()
    private let badges = BadgeWatcher()
    private var statusItem: NSStatusItem!
    private var isShowing = true
    private var heartbeat: Timer?
    private var fastTimer: Timer?
    private var displayLink: AnyObject?         // CADisplayLink, macOS 14+
    private var lastTick = CACurrentMediaTime()
    private var ledgesAt = 0.0
    private var isFindingLedges = false
    private let ledgeQueue = DispatchQueue(label: "ledges", qos: .userInteractive)
    private var hourAt = 0.0
    private var foePanel: FoePanel?
    private let reminders = Reminders(defaults: .standard)
    private var remindedAt = Date()
    private var reminderTimer: Timer?
    private let deletes = DeleteWatcher()
    private let inputs = InputWatcher()
    private let senses = Senses()
    private let servers = ServerWatcher()
    private var shotPanel: ShotPanel?
    private var lineHeight: CGFloat = 18        // of the text being deleted
    private var focusEnds: Date?
    private var diskCheckAt = Date()

    // The animals
    private var corgi: Pet?
    private var cat: Pet?
    private var duo: Duo?
    private lazy var encounters = Encounters(robot: brain, pets: [])
    private lazy var battle = Battle(robot: brain, pets: [])
    private lazy var party = Party(robot: brain, pets: [])
    private lazy var director = Director(encounters: encounters, battle: battle, party: party)
    private var roguePanel: RoguePanel?
    private var toyPanels: [ToyPanel] = []
    private var ropePanel: RopePanel?
    private var onStage: Set<String> = []       // whose fighting sheets are in memory
    private var hasFullScreen = false
    private var idle = 0.0                      // seconds since the user touched anything
    private var idleAt = 0.0
    private var ballPanel: BallPanel?
    private var playtime: Playtime?
    private var clickMonitor: Any?
    private var frontToBack: [Species] = []
    private var pets: [Pet] { [corgi, cat].compactMap { $0 } }

    func applicationDidFinishLaunching(_ notification: Notification) {
        connect()
        let area = NSScreen.main?.visibleFrame ?? .zero
        brain.place(at: CGPoint(x: area.midX, y: area.minY + 120))
        brain.scale = 0                         // makes applySettings size him
        updateAreas()
        setUpStatusItem()
        applySettings()
        NotificationCenter.default.addObserver(self, selector: #selector(updateAreas), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        startLoop()
        if settings.robot { brain.greet() } else { pets.first?.brain.greet(hour: Calendar.current.component(.hour, from: Date())) }
        // Runs even while he is hidden: a reminder brings him out.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.checkReminders() } }
        RunLoop.main.add(timer, forMode: .common)
        reminderTimer = timer
    }

    private func connect() {
        settings.onChange = { [weak self] in self?.applySettings() }
        settings.become = { [weak self] form in
            guard let self, self.settings.robot else { return }
            if let form { self.brain.become(form) } else { self.brain.becomeAny() }
            self.setFast(true)
        }
        settings.releaseFoe = { [weak self] in
            guard let self else { return }
            self.director.clear()
            self.brain.releaseFoe()
            self.setFast(true)
        }
        connectShows()
        settings.addReminder = { [weak self] text, minutes in
            guard let self else { return }
            self.reminders.add(text, at: Date().addingTimeInterval(Double(minutes) * 60))
            self.settings.reminders = self.reminders.items
        }
        settings.removeReminder = { [weak self] id in
            guard let self else { return }
            self.reminders.remove(id)
            self.settings.reminders = self.reminders.items
        }
        settings.reminders = reminders.items
        settings.focus = { [weak self] minutes in self?.focus(minutes) }
        settings.allowDeletes = { DeleteWatcher.ask() }
        settings.openServer = { port in
            if let url = URL(string: "http://localhost:\(port)") { NSWorkspace.shared.open(url) }
        }
        deletes.onDelete = { [weak self] hit in
            guard let self, self.isShowing, self.settings.robot else { return }
            self.lineHeight = hit.lineHeight
            self.brain.shoot(at: hit.point, big: hit.isBig)
            self.setFast(true)
        }
        brain.onShot = { [weak self] from, to, big in
            guard let self else { return }
            let window = self.shotPanel ?? ShotPanel()
            self.shotPanel = window
            window.fire(from: from, to: to, big: big, lineHeight: self.lineHeight)
        }
        senses.wits.onMoment = { [weak self] moment in
            guard let self, self.settings.react, self.isShowing else { return }
            self.director.sense(moment)
            self.setFast(true)
        }
        senses.wits.said = UserDefaults.standard.dictionary(forKey: "remarks") as? [String: Int] ?? [:]
        senses.start()
        inputs.onChange = { [weak self] fields in self?.clearFields(fields) }
        inputs.isTaken = { [weak self] p in
            guard let self, self.isShowing else { return false }
            let unit = max(self.settings.scale, 0.7), all = self.pets.map(\.brain.position) + (self.settings.robot ? [self.brain.position] : [])
            return all.contains { abs($0.x - p.x) < 170 * unit && $0.y - p.y < 60 * unit && p.y - $0.y < 140 * unit }
        }
        inputs.ownWindows = { [weak self] in [self?.popover.frame].compactMap { $0 } }
        servers.onChange = { [weak self] list, events in
            self?.settings.servers = list
            for event in events { self?.tell(event) }
        }
        panel.touch.onDrop = { [weak self] files in self?.prepare(files) }
        brain.onFoe = { [weak self] foe in self?.show(foe) }
        brain.onWin = { [weak self] in
            guard let self else { return }
            self.settings.wins += 1
            self.encounters.bugBeaten()
            if self.settings.talk { self.panel.say("Xong! Đã diệt \(self.settings.wins) bug rồi nha") }
        }
        settings.tryReminder = { [weak self] in self?.rehearse() }
        settings.refresh = { [weak self] in
            guard let self else { return }
            let mind = self.pet(self.settings.chosen)?.brain.mind
            let thought = self.settings.showsPet ? mind?.thought ?? "" : self.brain.thought
            if self.settings.thought != thought { self.settings.thought = thought }
            if let mind {
                if self.settings.needs != mind.needs { self.settings.needs = mind.needs }
                if self.settings.power != mind.power { self.settings.power = mind.power }
                if self.settings.hasStash != (mind.stash != nil) { self.settings.hasStash = mind.stash != nil }
                let title = mind.traits.title
                if self.settings.trait != title { self.settings.trait = title }
            }
            if self.settings.form != self.brain.form { self.settings.form = self.brain.form }
        }
        settings.toggleVisible = { [weak self] in self?.toggleVisible() }
        settings.loginItem = ({ SMAppService.mainApp.status == .enabled }, { [weak self] in self?.setLoginItem($0) })

        settings.perform = { [weak self] trick in self?.pet(self?.settings.chosen ?? .corgi)?.brain.perform(trick); self?.setFast(true) }
        settings.playTogether = { [weak self] game in self?.begin(.duo(game)) }
        settings.playWithRobot = { [weak self] game in self?.begin(.meet(game)) }
        settings.throwBall = { [weak self] in self?.throwBall() }
        settings.putBallAway = { [weak self] in self?.putBallAway() }
        // Mouse-only global monitors need no permission.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let left = event.type == .leftMouseDown
            MainActor.assumeIsolated {
                guard let self, self.isShowing else { return }
                self.pets.forEach { $0.brain.click(left: left) }
                if left { self.senses.wits.clicked(at: NSEvent.mouseLocation) }
            }
        }

        brain.onSay = { [weak self] text in
            guard let self, self.settings.talk || self.brain.announcing != nil else { return }
            self.panel.say(text)
        }
        brain.onHush = { [weak self] in self?.panel.hush() }
        brain.onOpen = { id in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
        panel.touch.onPickUp = { [weak self] in self?.brain.pickUp(); self?.setFast(true) }
        panel.touch.onLetGo = { [weak self] in self?.brain.letGo() }
        panel.touch.onPoke = { [weak self] in
            guard let self else { return }
            // In the middle of a match a click is a cheer.
            if !self.battle.cheer(for: self.brain), !self.party.cheer(for: self.brain) { self.brain.poke() }
            self.setFast(true)
        }
        panel.touch.onMenu = { [weak self] in self?.settings.page = .warrior; self?.togglePopover() }
        badges.onChange = { [weak self] unread, fresh in
            guard let self else { return }
            self.settings.unread = unread
            self.brain.update(unread: unread, fresh: fresh)
            // Without the robot a pet barks the news.
            if !self.settings.robot, self.focusEnds == nil, let news = fresh.first {
                self.petSays("\(news.app) có \(news.count.map { "\($0) thông báo" } ?? "thông báo mới") kìa!")
            }
            self.setFast(true)
        }
        watcher.onEvent = { [weak self] event in
            if case .keys(let count) = event { self?.director.presence.pressed(count); self?.inputs.typed(count); self?.senses.wits.pressed(count) }
            guard let self, self.settings.react, self.isShowing else { return }
            self.react(to: event)
            self.setFast(true)
        }
        watcher.start()
    }

    // MARK: Shows

    private func connectShows() {
        settings.playParty = { [weak self] game in self?.begin(.party(game)) }
        settings.releaseRogue = { [weak self] kind in self?.begin(.rogue(kind)) }
        settings.transformPet = { [weak self] in
            guard let self, let pet = self.pet(self.settings.chosen)?.brain else { return }
            self.director.clear()
            // Against the robot if he is there, else alone.
            if !self.battle.spar(pet) { self.battle.pose(pet) }
            self.setFast(true)
        }
        settings.runErrand = { [weak self] errand in
            guard let self, let pet = self.pet(self.settings.chosen)?.brain else { return }
            self.director.clear()
            pet.run(errand)
            self.setFast(true)
        }
        director.onClear = { [weak self] in self?.playtime?.stop() }
        brain.onFoeTime = { [weak self] in self?.director.foeTime() ?? false }
        battle.onRogue = { [weak self] rogue in self?.show(rogue) }
        battle.onEnd = { [weak self] kind, won in
            guard let self, won, case .rogue(let machine) = kind else { return }
            self.settings.beaten += 1
            if self.settings.talk { self.roguePanel?.say(machine.isBoss ? "Deadline đã bị hạ!" : "Đã hạ \(machine.title)!") }
        }
        if let data = UserDefaults.standard.data(forKey: "habits"), let habits = try? JSONDecoder().decode(Habits.self, from: data) { director.habits = habits }
        encounters.bonds = [.corgi: UserDefaults.standard.object(forKey: "bond.robot.corgi") as? Double ?? 0.5, .cat: UserDefaults.standard.object(forKey: "bond.robot.cat") as? Double ?? 0.5]
        director.bossDay = UserDefaults.standard.object(forKey: "bossDay") as? Int ?? -1
    }

    /// Something the user asked for in the control panel.
    private func begin(_ show: Director.Show) {
        director.clear()
        if case .party(.laser) = show { party.play(.laser, guided: true) } else { director.start(show) }
        setFast(true)
    }

    private func show(_ rogue: Rogue) {
        let window = RoguePanel()
        window.setScale(settings.scale * rogue.size)
        window.touch.onPoke = { [weak self, weak rogue] in
            guard let self, let rogue else { return }
            rogue.strike(from: Bool.random() ? 1 : -1)
            self.setFast(true)
        }
        rogue.onSay = { [weak self, weak window] text in if self?.settings.talk == true { window?.say(text) } }
        roguePanel?.orderOut(nil)
        roguePanel = window
        frontToBack = []
        if isShowing { window.orderFrontRegardless() }
        setFast(true)
    }

    /// Fighters need other sheets than strollers. The big ones for walking make room meanwhile.
    private func prepareSheets() {
        let heroes = Set(battle.fighters.map(\.mind.species)), small = settings.scale <= 0.5
        var names: Set<String> = settings.robot ? ["bot_spark_idle", "bot_spark_move"] : []
        for species in [Species.corgi, .cat] where species == .cat ? settings.cat : settings.corgi {
            let anims: [Anim] = heroes.contains(species) ? [.idle] + Anim.hero : small ? [.idle, .walk, .run, .sit, .shock, .look] : [.idle, .walk]
            names.formUnion(anims.map { species.prefix + $0.rawValue })
        }
        if let rogue = battle.rogue { names.formUnion(Rogue.sheets(rogue.kind)) }
        SheetStore.shared.keep(names)
    }

    private func showToys() {
        for (i, toy) in party.toys.enumerated() {
            if i == toyPanels.count { toyPanels.append(ToyPanel()) }
            let window = toyPanels[i]
            window.render(toy)
            if !window.isVisible { window.orderFrontRegardless() }
        }
        for window in toyPanels.dropFirst(party.toys.count) where window.isVisible { window.orderOut(nil) }
        if let rope = party.rope {
            let window = ropePanel ?? RopePanel()
            ropePanel = window
            window.render(rope, scale: settings.scale)
            if !window.isVisible { window.orderFrontRegardless() }
        } else if ropePanel?.isVisible == true { ropePanel?.orderOut(nil) }
    }

    private func show(_ foe: Foe) {
        let window = FoePanel()
        window.setScale(settings.scale)
        window.touch.onPoke = { [weak self, weak foe] in
            // The user may help out.
            guard let self, let foe else { return }
            foe.strike(from: self.brain.position.x < foe.position.x ? -1 : 1)
            self.setFast(true)
        }
        foe.onSay = { [weak self, weak window] text in if self?.settings.talk == true { window?.say(text) } }
        foePanel = window
        encounters.bugAppeared()
        if isShowing { window.order(.below, relativeTo: panel.windowNumber) }
    }

    // MARK: Helping with work

    private func focus(_ minutes: Int) {
        focusEnds = minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil
        settings.focusEnds = focusEnds
        brain.isFocusing = minutes > 0
        if minutes > 0, settings.talk { panel.say("Tập trung \(minutes) phút nha, mình canh cho!") }
        showFocus()
        setFast(true)
    }

    private func showFocus() {
        let left = focusEnds.map { max(1, Int(ceil($0.timeIntervalSinceNow / 60))) }
        statusItem?.length = left == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
        statusItem?.button?.imagePosition = left == nil ? .imageOnly : .imageLeading
        statusItem?.button?.title = left.map { "\($0)′" } ?? ""
    }

    private func checkWork(now: Date) {
        deletes.update(wanted: settings.shootDeletes)
        if settings.canShoot != DeleteWatcher.isAllowed { settings.canShoot = DeleteWatcher.isAllowed }
        if let end = focusEnds {
            if now >= end {
                focus(0)
                let held = badges.unread.map { news in news.app + (news.count.map { " \($0)" } ?? "") }.joined(separator: ", ")
                if !isShowing { toggleVisible() }
                brain.remind(.init(id: "focus", app: "", count: nil, text: "Hết giờ tập trung, giỏi quá! Nghỉ 5 phút nha." + (held.isEmpty ? "" : " Chưa xem: \(held)")))
            } else { showFocus() }
        }
        if now >= diskCheckAt {
            diskCheckAt = now.addingTimeInterval(1_800)
            let free = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage).flatMap { $0 } ?? .max
            let day = Calendar.current.startOfDay(for: now).timeIntervalSince1970
            if free < 20_000_000_000, UserDefaults.standard.double(forKey: "diskWarned") != day {
                UserDefaults.standard.set(day, forKey: "diskWarned")
                mention("Ổ đĩa chỉ còn \(free / 1_000_000_000) GB, dọn bớt đi bạn!", as: .hammer)
            }
        }
    }

    private func mention(_ text: String, as form: RobotForm) {
        if settings.robot { brain.mention(text, as: form) } else if focusEnds == nil { petSays(text) }
    }

    private func tell(_ event: ServerWatcher.Event) {
        switch event {
        case .started(let s): mention("\(s.project) chạy ở cổng \(s.port) rồi!", as: .drill)
        case .stopped(let s): mention("Ơ, \(s.project) (cổng \(s.port)) vừa tắt!", as: .fire)
        case .clash(let port, let names): mention("Cổng \(port) đang có \(names.joined(separator: " và ")) giành nhau!", as: .sword)
        }
        setFast(true)
    }

    private func prepare(_ files: [URL]) {
        panel.say("Để mình gói lại cho gọn!")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = FileHelper.prepare(files)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.panel.say(FileHelper.summary(result))
                    if !result.made.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(result.made) }
                }
            }
        }
    }

    private func checkReminders() {
        let now = Date(), elapsed = min(now.timeIntervalSince(remindedAt), 10)
        remindedAt = now
        checkWork(now: now)
        let idle = [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        // No break in the middle of a focus session.
        let notes = reminders.due(now: now, elapsed: focusEnds == nil ? elapsed : 0, idle: idle)
        if settings.reminders != reminders.items { settings.reminders = reminders.items }
        guard !notes.isEmpty else { return }
        if !isShowing {
            guard notes.contains(where: { $0.id != "break" }) else { return }
            toggleVisible()
        }
        // Without the robot a pet passes it on; with nobody there, he comes out for it.
        if !settings.robot, pets.isEmpty { settings.robot = true }
        if settings.robot { notes.forEach(brain.remind) } else { petSays(notes.compactMap(\.text).joined(separator: " ")) }
        setFast(true)
    }

    /// Shows what a reminder looks like, with an app that is always there to open.
    private func rehearse() {
        let news = RobotBrain.News(id: "com.apple.finder", app: "Finder", count: 1)
        brain.update(unread: badges.unread + [news], fresh: [news])
        setFast(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self else { return }
            self.brain.update(unread: self.badges.unread, fresh: [])
        }
    }

    @objc private func updateAreas() {
        SheetStore.shared.fit(points: PetPanel.cellPoints * settings.scale, backing: NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        clearFields(inputs.fields)
    }

    /// Nobody goes where the user types.
    private func clearFields(_ fields: [Field]) {
        let screens = NSScreen.screens.map(\.visibleFrame), areas = Clearing.areas(screens: screens, fields: fields, scale: settings.scale)
        let kept = Clearing.kept(screens: screens, fields: fields, scale: settings.scale)
        brain.areas = areas
        brain.screens = screens
        brain.fields = kept
        for pet in pets { pet.brain.areas = areas; pet.brain.screens = screens; pet.brain.fields = kept }
        playtime?.ball.areas = areas
        PetPanel.fields = kept.map(\.frame)
        // A show in that place is over; the others go on.
        if pets.contains(where: { $0.brain.inScene && $0.brain.isMisplaced }) || (brain.inScene && brain.isMisplaced) { director.clear() }
        battle.rogue?.move(into: areas)
        brain.foe?.move(into: areas)
        setFast(true)
    }

    /// After everything that moves anybody.
    private func keepClear(dt: Double) {
        guard !brain.fields.isEmpty || brain.isDodging || pets.contains(where: { $0.brain.isDodging }) else { return }
        pets.forEach { $0.brain.keepClear(dt: dt) }
        if settings.robot { brain.keepClear(dt: dt) }
    }

    // MARK: Who is there

    private func pet(_ species: Species) -> Pet? { species == .cat ? cat : corgi }

    /// Adds or removes characters after a switch was flipped.
    private func castChanged() {
        var changed = false
        for species in [Species.corgi, .cat] {
            let wanted = species == .cat ? settings.cat : settings.corgi, there = pet(species)
            guard wanted != (there != nil) else { continue }
            changed = true
            if let there {
                save()
                there.panel.orderOut(nil)
                if species == .cat { cat = nil } else { corgi = nil }
            } else {
                let new = Pet(species)
                if species == .cat { cat = new } else { corgi = new }
                bring(in: new)
            }
        }
        if changed {
            playtime?.stop()
            duo.map { UserDefaults.standard.set($0.bond, forKey: "bond") }
            pets.forEach { $0.brain.leaveScene() }
            duo = nil
            if let corgi, let cat {
                duo = Duo(dog: corgi.brain, cat: cat.brain)
                duo?.bond = UserDefaults.standard.object(forKey: "bond") as? Double ?? 0.5
            }
            encounters.pets = pets.map(\.brain)
            battle.pets = pets.map(\.brain)
            party.pets = pets.map(\.brain)
            director.pets = pets.map(\.brain)
            director.duo = duo
            if let ball = playtime?.ball {
                if pets.isEmpty { putBallAway() } else { playtime = Playtime(ball: ball, pets: pets.map(\.brain)) }
            }
            updateAreas()
            frontToBack = []
        }
        guard encounters.isOn != settings.robot || panel.isVisible != (settings.robot && isShowing) else { return }
        encounters.isOn = settings.robot
        battle.hasRobot = settings.robot
        party.hasRobot = settings.robot
        director.hasRobot = settings.robot
        if settings.robot, isShowing { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        if !settings.robot { foePanel?.orderOut(nil); if focusEnds != nil { focus(0) } }
        frontToBack = []
    }

    private func bring(in pet: Pet) {
        let brain = pet.brain, window = pet.panel, area = NSScreen.main?.visibleFrame ?? .zero
        brain.onSay = { [weak self, weak window] text in if self?.settings.talk == true { window?.say(text) } }
        brain.onHush = { [weak window] in window?.hush() }
        window.touch.onPickUp = { [weak self, weak brain] in brain?.pickUp(); self?.setFast(true) }
        window.touch.onLetGo = { [weak brain] in brain?.letGo() }
        window.touch.onPoke = { [weak self, weak brain] in
            guard let self, let brain else { return }
            if !self.battle.cheer(for: brain), !self.party.cheer(for: brain) { brain.poke() }
            self.setFast(true)
        }
        window.touch.onMenu = { [weak self] in
            self?.settings.chosen = pet.species
            self?.settings.page = .pets
            self?.togglePopover()
        }
        // Its memory; the first time, the one it had in Corgi Cursor.
        let key = "memory.\(pet.species.rawValue)"
        if let data = UserDefaults.standard.data(forKey: key) ?? UserDefaults(suiteName: "com.tranlinh.corgicursor")?.data(forKey: key),
           let memory = try? JSONDecoder().decode(Memory.self, from: data) {
            brain.mind.needs = memory.needs
            brain.mind.favorite = memory.favorite
            // Missing in what older versions saved.
            if let traits = memory.traits { brain.mind.traits = traits }
            if let tricks = memory.tricks { brain.mind.tricks = tricks }
            brain.mind.stash = memory.stash
            if let power = memory.power { brain.mind.store(power) }
            brain.mind.catchUp(hours: Date().timeIntervalSince(memory.date) / 3_600)
        }
        brain.place(at: CGPoint(x: pet.species == .cat ? area.maxX - 90 : area.minX + 90, y: area.minY + 40))
        if isShowing { window.orderFrontRegardless() }
    }

    private struct Memory: Codable {
        var needs: Needs
        var favorite: CGPoint?
        var date: Date
        var traits: Traits?
        var tricks: [String: Double]?
        var stash: Stash?
        var power: Double?
    }

    private func save() {
        for pet in pets {
            let mind = pet.brain.mind
            if let data = try? JSONEncoder().encode(Memory(needs: mind.needs, favorite: mind.favorite, date: Date(), traits: mind.traits, tricks: mind.tricks, stash: mind.stash, power: mind.power)) { UserDefaults.standard.set(data, forKey: "memory.\(pet.species.rawValue)") }
        }
        if let duo { UserDefaults.standard.set(duo.bond, forKey: "bond") }
        for (species, bond) in encounters.bonds { UserDefaults.standard.set(bond, forKey: "bond.robot.\(species.rawValue)") }
        if let data = try? JSONEncoder().encode(director.habits) { UserDefaults.standard.set(data, forKey: "habits") }
        UserDefaults.standard.set(director.bossDay, forKey: "bossDay")
        UserDefaults.standard.set(senses.wits.said, forKey: "remarks")
    }

    func applicationWillTerminate(_ notification: Notification) {
        save()
        deletes.update(wanted: false)
        ElectronHelp.release()
    }

    /// One voice at a time: the robot has the first word, the pets do the hands-on jobs without him.
    private func react(to event: Happening) {
        let robot = settings.robot
        if robot { brain.react(to: event) }
        switch event {
        case .dragStarted, .dragEnded: if !robot { pets.first?.brain.react(to: event) }
        case .keys, .copied: pets.first?.brain.react(to: event)
        case .wokeUp: pets.forEach { $0.brain.react(to: event) }
        default: if !robot || Int.random(in: 0..<3) == 0 { pets.randomElement()?.brain.react(to: event) }
        }
    }

    private func petSays(_ text: String) {
        guard let pet = pets.first(where: { $0.brain.canPlay }) ?? pets.first else { return }
        if pet.brain.canPlay { pet.brain.perform(.howl, silent: true) }
        pet.panel.say(text)
        setFast(true)
    }

    // MARK: Ball

    private func throwBall() {
        guard !pets.isEmpty else { return }
        director.clear()
        if playtime == nil {
            let area = NSScreen.main?.visibleFrame ?? .zero
            let ball = Ball(position: CGPoint(x: area.midX + .random(in: -200...200), y: area.midY)), window = BallPanel()
            window.touch.onPickUp = { [weak self] in self?.playtime?.ball.pickUp(); self?.setFast(true) }
            window.touch.onLetGo = { [weak self] in self?.playtime?.ball.letGo() }
            window.touch.onPoke = { [weak self] in self?.throwBall() }
            window.touch.onMenu = { [weak self] in self?.togglePopover() }
            ballPanel = window
            ball.scale = settings.scale
            playtime = Playtime(ball: ball, pets: pets.map(\.brain))
            settings.hasBall = true
            updateAreas()
            if isShowing { window.orderFrontRegardless() }
        }
        guard let ball = playtime?.ball, !ball.inMouth else { return }
        let unit = max(settings.scale, 0.7), side: Double = ball.position.x > (NSScreen.main?.visibleFrame.midX ?? 0) ? -1 : 1
        ball.toss(CGVector(dx: side * .random(in: 420...900) * unit, dy: .random(in: -260...260) * unit), up: .random(in: 380...620) * unit)
        setFast(true)
    }

    private func putBallAway() {
        playtime?.stop()
        playtime = nil
        ballPanel?.orderOut(nil)
        ballPanel = nil
        settings.hasBall = false
    }

    private func applySettings() {
        brain.autoForms = settings.autoForms
        brain.autoFoes = settings.foes
        director.allowsRogues = settings.foes
        SheetStore.shared.fit(points: PetPanel.cellPoints * settings.scale, backing: NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        castChanged()
        prepareSheets()                         // the others are loaded when needed
        playtime?.ball.scale = settings.scale
        for pet in pets {
            pet.brain.autoTricks = settings.autoForms
            if pet.species == .corgi { pet.brain.roams = !settings.follow }
            pet.brain.isSmooth = settings.scale <= 0.5
            if pet.brain.scale != settings.scale || !pet.isSized {
                pet.isSized = true
                director.clear()
                pet.brain.scale = settings.scale
                pet.panel.setScale(settings.scale)
            }
        }
        reminders.breakEvery = settings.breakEvery
        senses.wits.asksForBreaks = settings.breakEvery == 0
        deletes.update(wanted: settings.shootDeletes)
        inputs.update(wanted: settings.makesWay)
        settings.canShoot = DeleteWatcher.isAllowed
        if settings.watchServers { servers.start() } else { servers.stop() }
        if brain.scale != settings.scale {
            brain.scale = settings.scale
            panel.setScale(settings.scale)
            clearFields(inputs.fields)          // big ones need more room next to a field
        }
        if settings.remind { badges.start() } else {
            badges.stop()
            settings.unread = []
            brain.forgetNews()
        }
    }

    // MARK: Loop

    /// A 20 Hz heartbeat always runs. While something moves, the display link (60/120 Hz, in step
    /// with the screen) does the ticking and the heartbeat only steps in if the link stalls.
    private func startLoop() {
        lastTick = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 20, target: self, selector: #selector(slowTick), userInfo: nil, repeats: true)
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
        if #available(macOS 14, *), let view = panel.contentView {
            let link = view.displayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        setFast(true)
    }

    private func stopLoop() {
        heartbeat?.invalidate()
        heartbeat = nil
        fastTimer?.invalidate()
        fastTimer = nil
        if #available(macOS 14, *) { (displayLink as? CADisplayLink)?.invalidate() }
        displayLink = nil
    }

    private func setFast(_ fast: Bool) {
        guard heartbeat != nil else { return }
        if #available(macOS 14, *), let link = displayLink as? CADisplayLink {
            if link.isPaused == fast { link.isPaused = !fast }
        } else if fast, fastTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            RunLoop.main.add(timer, forMode: .common)
            fastTimer = timer
        } else if !fast {
            fastTimer?.invalidate()
            fastTimer = nil
        }
    }

    @objc private func slowTick() {
        if CACurrentMediaTime() - lastTick > 0.04 { tick() }
    }

    @objc private func tick() {
        let now = CACurrentMediaTime(), mouse = NSEvent.mouseLocation, buttons = NSEvent.pressedMouseButtons
        watcher.poll(now: now)
        if now >= ledgesAt {
            // More often while a window is dragged, with somebody on it or a text field in it, and while a search bar unfolds.
            let isRiding = brain.perch != nil || pets.contains { $0.brain.perch != nil }
            ledgesAt = now + (isRiding ? 0.05 : buttons & 1 != 0 && !inputs.fields.isEmpty ? 0.12 : inputs.bars.isEmpty ? 0.7 : 0.2)
            findLedges()
        }
        if now >= hourAt {
            hourAt = now + 60
            brain.hour = Calendar.current.component(.hour, from: Date())
            pets.forEach { $0.brain.mind.hour = brain.hour }
            save()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let raw = now - lastTick, dt = min(raw, 0.1), robot = settings.robot
        if now >= idleAt {
            idleAt = now + 1
            idle = [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        }
        senses.poll(now: now)
        senses.wits.moved(to: mouse)
        senses.wits.tick(dt: dt, idle: idle)
        director.presence.isInCall = senses.isInCall && settings.restful
        director.tick(dt: dt, idle: idle, isFocusing: focusEnds != nil, hasFullScreen: hasFullScreen && settings.restful)
        duo?.tick(dt: dt)
        playtime?.tick(dt: dt, cursor: mouse)
        encounters.tick(dt: dt)
        battle.tick(dt: dt)
        party.tick(dt: dt, cursor: mouse)
        let fighting = Set(battle.fighters.map(\.mind.species.rawValue) + (battle.rogue.map { ["\($0.kind)"] } ?? []))
        if fighting != onStage { onStage = fighting; prepareSheets() }
        for pet in pets {
            if buttons & 1 == 0 { pet.panel.touch.finish() }
            pet.brain.tick(dt: raw, cursor: mouse)
        }
        if robot {
            if buttons & 1 == 0 { panel.touch.finish() }
            brain.tick(dt: raw, cursor: mouse)
        }
        encounters.settle()
        battle.settle()
        keepClear(dt: dt)
        lastTick = now
        for pet in pets {
            pet.panel.render(pet.brain, now: now)
            pet.panel.updateTouch(pet.brain, mouse: mouse, buttons: buttons)
        }
        if let playtime, let ballPanel {
            if buttons & 1 == 0 { ballPanel.touch.finish() }
            ballPanel.render(playtime.ball, mouse: mouse, buttons: buttons)
        }
        if robot {
            panel.render(brain, now: now)
            panel.updateTouch(brain, mouse: mouse, buttons: buttons)
        }
        if let window = foePanel {
            if let foe = brain.foe {
                if buttons & 1 == 0 { window.touch.finish() }
                window.render(foe, scale: settings.scale)
                window.updateTouch(foe, mouse: mouse, buttons: buttons)
            } else {
                window.orderOut(nil)
                foePanel = nil
            }
        }
        if let window = roguePanel {
            if let rogue = battle.rogue {
                if buttons & 1 == 0 { window.touch.finish() }
                window.render(rogue)
                window.updateTouch(rogue, mouse: mouse, buttons: buttons)
            } else {
                window.orderOut(nil)
                roguePanel = nil
                frontToBack = []
            }
        }
        showToys()
        stack()
        let ballRolls = playtime.map { $0.isPlaying || ($0.ball.isMoving && !$0.ball.inMouth) } ?? false
        setFast((robot && brain.isLively) || ballRolls || battle.isOn || battle.rogue != nil || party.game != nil || pets.contains { $0.brain.isLively })
    }

    private func findLedges() {
        guard !isFindingLedges, let top = NSScreen.screens.first?.frame.maxY else { return }
        isFindingLedges = true
        let minimum = 130 * settings.scale, screens = NSScreen.screens.map(\.frame)
        ledgeQueue.async { [weak self] in
            let view = WindowLedges.current(minimum: minimum, top: top, screens: screens), ledges = view.ledges
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isFindingLedges = false
                    self.hasFullScreen = view.isFull
                    self.inputs.sees(view.windows, bars: view.bars)
                    self.senses.wits.windows(view.windows.count)
                    PetPanel.isCamouflaged = view.isCapturing && self.settings.hidesFromShots
                    if self.party.ledges != ledges { self.party.ledges = ledges }
                    if self.brain.ledges != ledges { self.brain.ledges = ledges }
                    for pet in self.pets where pet.brain.ledges != ledges { pet.brain.ledges = ledges }
                }
            }
        }
    }

    /// Whoever stands lower on the screen is closer to the viewer.
    private func stack() {
        guard isShowing else { return }
        // Riders are drawn in front of whoever carries them.
        let isRidden = battle.rogue?.isSpinning == true
        var all: [(species: Species, y: CGFloat, window: NSPanel)] = pets.map { ($0.species, $0.brain.position.y - ($0.species == .cat && (battle.isTower || isRidden) ? 30 : 0), $0.panel) }
        if settings.robot { all.append((.robot, brain.position.y - (encounters.isRiding || battle.isTower ? 12 : 0), panel)) }
        if let rogue = battle.rogue, let roguePanel { all.append((.rogue, rogue.position.y, roguePanel)) }
        guard all.count > 1 else { return }
        // Nearly level ones keep their order, so they do not flicker.
        var order = frontToBack.compactMap { name in all.first { $0.species == name } }
        order += all.filter { new in !order.contains { $0.species == new.species } }
        for _ in order.indices { for i in 1..<order.count where order[i].y < order[i - 1].y - 4 { order.swapAt(i, i - 1) } }
        guard order.map(\.species) != frontToBack else { return }
        frontToBack = order.map(\.species)
        for (upper, lower) in zip(order, order.dropFirst()).reversed() { upper.window.order(.above, relativeTo: lower.window.windowNumber) }
        for window in toyPanels where window.isVisible { window.orderFrontRegardless() }
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        if let cell = Stills.of(.spark),
           let face = cell.cropping(to: CGRect(x: cell.width * 27 / 100, y: cell.height * 18 / 100, width: cell.width * 46 / 100, height: cell.height * 46 / 100)) {
            button.image = NSImage(cgImage: face, size: NSSize(width: 21, height: 21))
        } else {
            button.title = "⚡️"
        }
        button.setAccessibilityLabel("Sét Nhí")
        button.target = self
        button.action = #selector(togglePopover)
    }

    @objc private func togglePopover() {
        if let button = statusItem.button { popover.toggle(from: button) }
    }

    private func setLoginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func toggleVisible() {
        isShowing.toggle()
        if isShowing {
            if settings.robot { panel.orderFrontRegardless(); foePanel?.orderFrontRegardless() }
            pets.forEach { $0.panel.orderFrontRegardless() }
            roguePanel?.orderFrontRegardless()
            ballPanel?.orderFrontRegardless()
            frontToBack = []
            startLoop()
        } else {
            stopLoop()
            panel.orderOut(nil)
            foePanel?.orderOut(nil)
            pets.forEach { $0.panel.orderOut(nil) }
            ballPanel?.orderOut(nil)
            roguePanel?.orderOut(nil)
            toyPanels.forEach { $0.orderOut(nil) }
            ropePanel?.orderOut(nil)
        }
        settings.isVisible = isShowing
    }
}

/// One animal: its behaviour and its window.
@MainActor
final class Pet {
    let species: Species
    let brain: PetBrain
    let panel: AnimalPanel
    var isSized = false

    init(_ species: Species) {
        self.species = species
        brain = PetBrain(position: .zero, species: species)
        panel = AnimalPanel(species: species)
    }
}
