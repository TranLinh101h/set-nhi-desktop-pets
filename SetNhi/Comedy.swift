import Foundation

/// The comic games. Each is a short sketch with a set-up and a punchline, told in steps like the other games of Party.
extension Party {
    func comedy(_ game: Game, dt: Double) {
        switch game {
        case .meeting: meeting()
        case .photo: photo()
        case .skip: skip(dt: dt)
        case .banana: banana()
        case .cloud: cloud(dt: dt)
        case .statue: statue()
        case .magic: magic()
        case .hiccup: hiccup()
        case .copycat: copycat()
        case .drama: drama()
        case .cool: cool()
        case .gym: gym()
        default: finish()
        }
    }

    private var actors: [PetBrain] { cast.compactMap { $0 as? PetBrain } }
    private var robotPlays: Bool { cast.contains { $0 === robot } }
    private var icon: CGFloat { 40 * max(scale, 0.6) }
    /// Back and forth between -1 and 1.
    private func wave(_ speed: Double, _ t: Double? = nil) -> CGFloat { CGFloat(sin((t ?? total) * speed)) }

    /// A place for a group of this width that fits into the free part of the screen.
    private func middle(width: CGFloat, near p: CGPoint) -> CGPoint {
        let half = min(width / 2, area.width / 2)
        return CGPoint(x: min(max(p.x, area.minX + half), area.maxX - half), y: min(max(p.y, area.minY), area.maxY))
    }

    /// Only once per step: the first time `time` gets there. `count` keeps track.
    private func at(_ second: Double, _ number: Int, _ action: () -> Void) {
        guard count == number, time >= second else { return }
        count += 1
        action()
    }

    // MARK: An urgent meeting

    private static let agenda: [(topic: String, dog: String, cat: String, result: String)] = [
        ("Nội dung: sếp ngồi lâu quá.", "Đề nghị sếp dắt em đi dạo!", "Đề nghị tui nằm lên bàn phím.", "Thông qua: sếp đứng dậy vươn vai!"),
        ("Nội dung: ai ăn vụng pate?", "Em... em có alibi!", "Có chứng cứ không mà nói?", "Kết luận: do con chuột máy tính."),
        ("Nội dung: họp hơi nhiều.", "Vậy mai họp tiếp nha?", "Cuộc họp này nên là một email.", "Chốt: mai họp bàn giảm họp."),
        ("Nội dung: ai trực đêm canh bug?", "Mèo thức đêm mà, mèo đi!", "Tui thức để chơi, không để làm.", "Ghi nhận: bug tự canh nhau."),
        ("Nội dung: KPI dễ thương.", "Em vượt 200% luôn!", "KPI đó tui đặt ra.", "Cả team đạt. Thưởng: một ánh nhìn."),
        ("Nội dung: ngân sách pate quý này.", "Gấp đôi! Không, gấp ba!", "Chuyển hết sang quỹ cá.", "Đã duyệt: không đồng nào."),
        ("Nội dung: deadline là hôm qua.", "Vậy hôm qua mình làm nha!", "Ai chọn cái ngày đó vậy?", "Chốt: dời hôm nay sang tuần sau.")]

    private func meeting() {
        let pets = actors
        guard robotPlays, let sleeper = pets.last else { return finish() }
        let topic = Self.agenda[act % Self.agenda.count], talkers = pets.map { pet in (pet, pet.mind.species == .cat ? topic.cat : topic.dog) }
        if step == 0 {
            if count == 0 {
                count = 1
                act = .random(in: 0..<Self.agenda.count)
                spot = middle(width: 330 * unit, near: robot.position)
                say(robot, ["Họp khẩn! Ai trễ trừ pate!", "Alo alo, họp gấp 5 phút!", "Tập trung! Họp nhanh thôi, hứa!"])
            }
            var places: [(who: Performer, at: CGPoint)] = [(robot, CGPoint(x: spot.x + 100 * unit, y: spot.y))]
            for (i, pet) in pets.enumerated() { places.append((pet, CGPoint(x: spot.x - (10 + 84 * CGFloat(i)) * unit, y: spot.y - 10 * scale * CGFloat(i)))) }
            guard gather(places, speed: 380) else { return }
            count = 0
            return enter(1)
        }
        let paper = CGPoint(x: robot.position.x - 34 * scale, y: robot.position.y + (74 + 2 * wave(3)) * scale)
        toys = [Toy(kind: .agenda, position: paper, size: icon, angle: 0.06 * wave(2))]
        let speaks = time > 7.4 ? 9 : Int((time - 2.5) / 2.4)
        robot.pose(time > 10.6 ? .dance : .idle, facingLeft: true)
        for (i, pet) in pets.enumerated() {
            if pet === sleeper, time > 6.5, time < 9.3 { pet.act(.sleep, facingRight: true) }
            else if time > 10.8 { pet.act(.dance, facingRight: true) }
            else if time > 7.4 { pet.act(.pawR, facingRight: true) }
            else if time > 2.5, speaks == i { pet.act(.beg, facingRight: true) }
            else { pet.act(.sit, facingRight: true) }
        }
        at(0.1, 0) { say(robot, [topic.topic]) }
        at(2.5, 1) { say(talkers[0].0, [talkers[0].1]) }
        at(4.9, 2) { if talkers.count > 1 { say(talkers[1].0, [talkers[1].1]) } else { robot.pop(.dots); say(robot, ["Ờ... còn ai ý kiến không?"]) } }
        if time > 6.8, time < 9.3 { every(0.8) { sleeper.pop(.zzz, above: 60, size: 18, life: 1.3) } }
        at(7.4, 3) { say(robot, ["Biểu quyết! Ai đồng ý giơ chân!"]) }
        at(9.3, 4) {
            sleeper.pop(.bang)
            sleeper.jolt(-7)
            say(sleeper, sleeper.mind.species == .cat ? ["HẢ? Tui phản đối! ...Phản đối gì vậy?", "Tui đâu có ngủ. Tui nghe bằng mắt nhắm."] : ["DẠ EM ĐỒNG Ý! ...Mà đồng ý gì ạ?", "Em không ngủ! Em đang suy nghĩ sâu!"])
        }
        at(11.4, 5) {
            say(robot, [topic.result])
            robot.burst([.popper, .sparkle, .star], count: 6)
        }
        if time > 14 { everyoneHadFun(0.1); finish() }
    }

    // MARK: A group photo

    /// Three takes, two of them ruined.
    private func photo() {
        let pets = actors
        guard let boss = cast.last, let clown = pets.first(where: { $0.mind.species == .cat }) ?? pets.first else { return finish() }
        let sneezer = pets.first { $0 !== clown } ?? clown
        if step == 0 {
            if count == 0 {
                count = 1
                spot = middle(width: (190 + 90 * CGFloat(cast.count)) * unit, near: boss.position)
                say(boss, ["Chụp hình công ty nè! Đứng vô!", "Selfie cái coi! Xích lại!", "Lại đây chụp hình đăng story!"])
            }
            let left = spot.x - 45 * CGFloat(cast.count) * unit
            guard gather(cast.enumerated().map { i, who in (who, CGPoint(x: left + (20 + 86 * CGFloat(i)) * unit, y: spot.y)) }) else { return }
            from = CGPoint(x: left + (86 * CGFloat(cast.count) + 70) * unit, y: spot.y)
            count = 0
            act = 0
            return enter(1)
        }
        let isShot = time > 2.7, falls = act == 2 && time > 3.6
        let tilt: CGFloat = falls ? -1.4 * CGFloat(min(1, (time - 3.6) / 0.3)) : 0.04 * wave(5), body: CGFloat = icon * (isShot && time < 2.85 ? 1.38 : 1.15)
        toys = [Toy(kind: .camera, position: CGPoint(x: from.x, y: from.y + icon * (falls ? 0.42 : 0.62)), size: body, angle: tilt)]
        for who in cast {
            guard let pet = who as? PetBrain else {
                robot.pose(act == 2 && isShot ? .dance : .idle, facingLeft: false)
                continue
            }
            switch act {
            case 0 where pet === clown && time > 1.6: pet.act(.twerk, facingRight: false)
            case 1 where pet === sneezer && time > 1.9: pet.act(.sneeze, facingRight: true)
            case 2 where isShot && time > 3.9: pet.act(.shock, facingRight: true)
            case 2 where time > 1.4: pet.act(pet === clown ? .love : .dance, facingRight: true)
            default: pet.act(.sit, facingRight: true)
            }
        }
        let calls = [["Ba...", "Hai...", "Cười lên!"], ["Lại nha! Ba...", "Hai...", "Nói 'pate'!"], ["Lần cuối! Ba...", "Hai...", "PATEEE!"]][min(act, 2)]
        for i in 0..<3 { at(Double(i) * 0.9, i) { say(boss, [calls[i]]) } }
        at(2.7, 3) {
            let lens = CGPoint(x: from.x - 14 * scale, y: from.y + icon * 0.6)
            boss.fx.emit(.sparkle, at: lens, life: 0.35, size: 130 * max(scale, 0.6), grow: 1.6, front: true)
            for who in cast { (who as? PetBrain)?.flash() }
        }
        switch act {
        case 0:
            at(3.4, 4) { say(boss === clown ? clown : boss, boss === clown ? ["Chụp trúng mông rồi! Đẹp ghê."] : ["Ai đưa mông vô ống kính vậy?!", "Hình có đúng một cái mông."]) }
            at(5.2, 5) { say(clown, clown.mind.species == .cat ? ["Góc nghiêng thần thánh của tui đó.", "Đó là góc đẹp nhất của tui."] : ["Mông em ăn ảnh lắm!", "Fan em đòi mông mà."]) }
            guard time > 7 else { return }
        case 1:
            at(3.4, 4) { sneezer.burst([.drop], count: 6, speed: 220, size: 14); say(sneezer, ["HẮT XÌ!!!", "Ắt... XÌIII!"]) }
            at(4.8, 5) { say(boss === sneezer ? sneezer : boss, ["Mờ hết trơn. Có mình tui rõ.", "Ống kính ướt luôn rồi!"]) }
            guard time > 6.6 else { return }
        default:
            at(3.4, 4) { say(boss, ["Đẹp! Xuất sắc! Đăng liền!"]) }
            at(4.0, 5) { boss.fx.emit(.dust, at: from, life: 0.5, size: 44 * scale, grow: 1.4, front: true); boss.jolt(-5) }
            at(4.6, 6) { say(clown, ["Ủa... máy ảnh té rồi.", "Có ai bấm lưu chưa?"]) }
            at(6.4, 7) { boss.pop(.dots); say(boss, ["...Thôi, kỷ niệm ở trong tim.", "Quên gắn thẻ nhớ rồi mọi người ơi."]) }
            guard time > 8.4 else { return }
            everyoneHadFun(0.12)
            return finish()
        }
        act += 1
        count = 0
        enter(1)
    }

    // MARK: The skipping rope

    private func skip(dt: Double) {
        guard robotPlays, let dog, let cat else { return finish() }
        let gap = min(104 * scale, area.width / 2)
        if step == 0 {
            if count == 0 {
                count = 1
                act = .random(in: 4...8)            // jumps until it goes wrong
                spot = middle(width: 2 * gap + 60 * scale, near: dog.position)
                say(robot, ["Nhảy dây! Ai cao cẳng nhảy trước!", "Quay dây nè, corgi vô đi!"])
            }
            guard gather([(robot, CGPoint(x: spot.x - gap, y: spot.y)), (dog, spot), (cat, CGPoint(x: spot.x + gap, y: spot.y))]) else { return }
            drift = 0
            count = 0
            pull = 0
            return enter(1)
        }
        let period = 0.96, high: CGFloat = 116 * scale, low: CGFloat = -38 * scale
        /// Hands of the two at the ends.
        func swing(_ bow: CGFloat) {
            rope = Rope(from: CGPoint(x: robot.position.x + 26 * scale, y: robot.position.y + 40 * scale), to: CGPoint(x: cat.position.x - 24 * scale, y: cat.position.y + 40 * scale), knot: nil, bow: bow)
        }
        switch step {
        case 1:
            // Overhead at the beginning of a turn, under the feet in the middle of it.
            let turn = time / period, phase = turn.truncatingRemainder(dividingBy: 1)
            swing((high + low) / 2 + (high - low) / 2 * CGFloat(cos(turn * 2 * Double.pi)))
            robot.pose(.idle, facingLeft: false, at: CGPoint(x: spot.x - gap, y: spot.y))
            cat.act(.beg, facingRight: false, at: CGPoint(x: spot.x + gap, y: spot.y))
            let fails = Int(turn) >= act, air = CGFloat((phase - 0.22) / 0.56)
            if air > 0, air < 1, !fails {
                dog.act(.shock, facingRight: true, at: spot)
                dog.sceneLift = 52 * scale * 4 * air * (1 - air)
            } else {
                dog.sceneLift = nil
                dog.act(.idle, facingRight: true, at: spot)
            }
            if Int(turn) == count, phase > 0.24, !fails {
                count += 1
                robot.jolt(2)
                dog.jolt(4)
                if count == 1 || count % 2 == 0 { say(robot, [["Một!", "Hai!", "Ba!", "Bốn!", "Năm!", "Sáu!", "Bảy!", "Tám!"][min(count - 1, 7)]]) } else if count == 3 { say(dog, ["Em bay nè! Em bay nè!", "Chân ngắn vẫn nhảy tốt!"]) }
            }
            guard fails, phase > 0.42 else { return }
            dog.sceneLift = nil
            dog.shove(CGVector(dx: 150 * unit, dy: 0))
            dog.jolt(-9)
            dog.burst([.star, .bang], count: 7)
            say(dog, ["Á! Dây nó cố ý!", "Ui da! Ai quay nhanh vậy!"])
            count = 0
            enter(2)
        case 2:
            // The rope hangs around it.
            if time < 0.8 { swing(low) } else { rope = nil }
            dog.act(time < 1 ? .tumble : .dizzy, facingRight: true)
            robot.pose(time > 1 ? .dance : .idle, facingLeft: false)
            cat.act(time > 1.2 ? .roll : .shock, facingRight: false)
            at(1.3, 0) { say(cat, ["Há há! Chân ngắn ba phân!", "Té mà cũng tròn nữa chứ!"]) }
            at(3.2, 1) { say(dog, ["Giỏi thì vô nhảy đi!", "Mèo thử đi rồi biết!"]) }
            guard time > 4.8 else { return }
            count = 0
            enter(3)
        default:
            // The cat's turn.
            let place = CGPoint(x: spot.x + 6 * scale, y: spot.y)
            if time < 1.4 {
                cat.go(to: place, speed: 240 * unit)
                dog.go(to: CGPoint(x: spot.x + gap, y: spot.y), speed: 260 * unit)
                robot.pose(.idle, facingLeft: false)
                return
            }
            dog.act(time > 5 ? .angry : .sit, facingRight: false)
            cat.act(time < 2.4 ? .stretch : time < 3.1 ? .yawn : .lounge, facingRight: true)
            at(1.4, 0) { say(cat, ["Coi chuyên nghiệp nhảy nè. Khởi động đã.", "Nhìn đây mà học. Hít sâu..."]) }
            at(3.4, 1) { say(cat, ["Xong. Tui nhảy trong đầu 100 cái rồi.", "Thôi mệt. Nằm cũng là một môn."]) }
            at(5.1, 2) { dog.pop(.dots); say(dog, ["Ăn gian! Trọng tài đâu?!"]) }
            at(6.6, 3) { robot.burst([.crown, .star], count: 4); say(robot, ["Mèo thắng. Luật ghi vậy.", "Trọng tài cũng sợ mèo cào."]) }
            if time > 8.6 { everyoneHadFun(0.14); finish() }
        }
    }

    // MARK: A banana peel

    private func banana() {
        let pets = actors
        guard let first = pets.first else { return finish() }
        let second = pets.count > 1 ? pets[1] : first, size = icon * 0.9
        func peel(_ p: CGPoint, _ angle: CGFloat = 0) { toys = [Toy(kind: .peel, position: CGPoint(x: p.x, y: p.y + size * 0.3), size: size, angle: angle)] }
        switch step {
        case 0:
            if count == 0 {
                count = 1
                spot = middle(width: 420 * unit, near: first.position)
                let source: CGPoint = robotPlays ? CGPoint(x: spot.x, y: spot.y + 40 * scale) : CGPoint(x: spot.x + 30 * scale, y: spot.y + 260 * scale)
                from = source
                if robotPlays { say(robot, ["Chuối ngon ghê. Vỏ để... đây.", "Ăn xong rồi, vứt đại vậy."]) }
            }
            var places: [(who: Performer, at: CGPoint)] = [(first, CGPoint(x: spot.x - 185 * unit, y: spot.y))]
            if second !== first { places.append((second, CGPoint(x: spot.x + 150 * unit, y: spot.y + 24 * scale))) }
            if robotPlays { places.append((robot, CGPoint(x: spot.x + 30 * unit, y: spot.y + 6 * scale))) }
            guard gather(places, speed: 380) else { return }
            from = robotPlays ? CGPoint(x: robot.position.x, y: robot.position.y + 44 * scale) : from
            if robotPlays { robot.head(to: clamp(CGPoint(x: spot.x + 205 * unit, y: spot.y + 60 * scale)), speed: 200 * unit) }
            enter(1)
        case 1:
            // It comes down where somebody is going to walk.
            let p = CGFloat(min(time / 0.6, 1))
            peel(CGPoint(x: from.x + (spot.x - from.x) * p, y: from.y + (spot.y - from.y) * p + 40 * scale * 4 * p * (1 - p)), 6 * (1 - p))
            first.act(.idle, facingRight: true)
            if second !== first, !second.isMoving { second.act(.groom, facingRight: false) }
            guard time > 1 else { return }
            say(first, first.mind.species == .cat ? ["La la la... đời mèo đẹp quá...", "Quý tộc đi dạo đây."] : ["La la la... đời em đẹp ghê...", "Đi dạo thôi! Có gì xui được đâu!"])
            count = 0
            enter(2)
        case 2, 5:
            // Innocently on its way.
            let who = step == 2 ? first : second
            peel(spot)
            who.head(to: CGPoint(x: spot.x + (who.position.x < spot.x ? 60 : -60) * scale, y: spot.y), speed: 170 * unit)
            if !robotPlays || !robot.isMoving, robotPlays { robot.pose(.idle, facingLeft: true) }
            every(0.5) { who.pop(.note, size: 18) }
            guard abs(who.position.x - spot.x) < 14 * unit || time > 5 else { return }
            let side: CGFloat = who.direction <= 8 ? 1 : -1
            pull = side
            who.act(.tumble, facingRight: side > 0)
            who.shove(CGVector(dx: side * 620 * unit, dy: 0))
            who.jolt(8)
            who.burst([.star, .bang], count: 6)
            say(who, step == 2 ? ["Á Á Á ÁÁÁ!", "Ủaaaaaaa?!"] : who.mind.species == .cat ? ["MÉOOOOOO!!!", "Ơ KHÔNGGGG!"] : ["LẠI NỮA HẢAAAA?!", "Ơ KHÔNGGGG!"])
            count = 0
            enter(step + 1)
        case 3, 6:
            // The peel takes off as well and lands a little further on.
            let who = step == 3 ? first : second, p = CGFloat(min(time / 0.9, 1)), next = clamp(CGPoint(x: spot.x + pull * (step == 3 ? 60 : 30) * unit, y: spot.y))
            who.act(time < 1 ? .tumble : .dizzy, facingRight: pull > 0)
            peel(CGPoint(x: spot.x + (next.x - spot.x) * p, y: spot.y + 150 * scale * 4 * p * (1 - p)), 14 * p)
            let machine: Performer? = robotPlays ? robot : nil
            let other: Performer? = first === second ? (step == 3 ? machine : nil) : step == 3 ? second : first
            if let pet = other as? PetBrain { pet.act(time > 0.7 ? .roll : .shock, facingRight: pull < 0) } else if robotPlays { robot.pose(time > 0.7 ? .dance : .idle, facingLeft: true) }
            at(1.1, 0) { if let other { say(other, step == 3 ? ["HÁ HÁ HÁ! Coi kìa!", "Đường rộng vậy mà cũng đạp trúng!", "Quay chậm lại coi! Há há!"] : ["HÁ HÁ! Nghiệp tới nhanh ghê!", "Cười người hôm trước, hôm sau người cười!"]) } }
            at(2.6, 1) { if step == 3 { say(who, second === first ? ["Ai để vỏ chuối ở đây?!"] : ["Cười gì? Bữa sau tới lượt!", "Em... em lau nhà bằng lưng đó!"]) } else { say(who, ["Tui... cố ý trượt cho duyên.", "Không ai thấy gì hết nha."]) } }
            guard time > (step == 3 ? 4 : 4.2) else { return }
            spot = next
            count = 0
            if step == 6 { everyoneHadFun(0.14); return finish() }
            enter(4)
        default:
            // The one who laughed has to come past it too.
            peel(spot)
            let start = CGPoint(x: spot.x + (second.position.x > spot.x ? 150 : -150) * unit, y: spot.y)
            if second !== first { first.act(.sit, facingRight: second.position.x > first.position.x) }
            guard gather([(second, start)], speed: 300, within: 3) else { return }
            say(second, second.mind.species == .cat ? ["Phải biết nhìn đường chứ. Như tui nè.", "Dáng đi của người thắng cuộc."] : ["Lần này em cẩn thận nha...", "Em nhớ chỗ đó rồi, khỏi lo!"])
            enter(5)
        }
    }

    // MARK: The rain cloud

    private func cloud(dt: Double) {
        let pets = actors
        guard let first = pets.first else { return finish() }
        let other = pets.count > 1 ? pets[1] : nil, victim = step >= 3 ? other ?? first : first
        // Higher than what the victim has to say about it.
        let size = 84 * max(scale, 0.55), above = 96 * scale + 52 + size * 0.36
        if step == 0 {
            act = .random(in: 0..<2)
            dot = CGPoint(x: first.position.x + (first.position.x < area.midX ? 1 : -1) * 320 * unit, y: first.position.y + above + 60 * scale)
            say(first, first.mind.species == .cat ? ["Trời đẹp. Tui sẽ nằm phơi nắng."] : ["Hôm nay trời đẹp ghê!", "Nắng ấm! Đi chơi thôi!"])
            count = 0
            enter(1)
        }
        // Always a little late, but it never gives up.
        let target = CGPoint(x: victim.position.x, y: victim.position.y + victim.lift + above), blend = CGFloat(1 - exp(-dt * (step == 5 ? 0 : 2.6)))
        dot = CGPoint(x: dot.x + (target.x - dot.x) * blend, y: dot.y + (target.y - dot.y) * blend)
        let isOver = abs(dot.x - victim.position.x) < 40 * scale, rains = isOver && (step == 2 || step == 4 || (step == 1 && time > 1.6))
        let fade = step == 5 ? CGFloat(max(0, 1 - time / 0.6)) : CGFloat(min(1, total / 0.5))
        toys = [Toy(kind: .cloud, position: CGPoint(x: dot.x, y: dot.y + 3 * scale * wave(3)), size: step == 5 ? size * (0.7 + 0.3 * fade) : size, opacity: fade)]
        if rains {
            every(0.055) { victim.fx.emit(.drop, at: CGPoint(x: dot.x + .random(in: -30...30) * scale, y: dot.y - 24 * scale), velocity: CGVector(dx: 0, dy: -(above - 40 * scale) / 0.42), life: 0.42, size: .random(in: 9...13) * max(scale, 0.7), front: true) }
        }
        switch step {
        case 1:
            first.act(.idle, facingRight: true)
            if let other, !other.isMoving { other.act(.sit, facingRight: first.position.x > other.position.x) }
            guard time > 2.6 else { return }
            first.pop(.bang)
            say(first, ["Ủa? Mưa?!", "Có mỗi chỗ em mưa?!"])
            count = 0
            enter(2)
        case 2:
            // Runs, and it comes along.
            other?.act(time > 2 ? .roll : .sit, facingRight: first.position.x > other!.position.x)
            at(1.8, 0) { if let other { say(other, ["Há há! Mây riêng luôn, sang vậy!", "Xui ghê ha. Tui khô ráo nè."]) } }
            at(3.8, 1) { say(first, ["Đừng theo tao nữa mà!", "Em tắm hôm qua rồi!!!"]) }
            if time < 5.4 {
                if !first.isMoving || time - Double(pull) > 1.2 {
                    pull = CGFloat(time)
                    first.go(to: clamp(CGPoint(x: first.position.x + (first.position.x < area.midX ? 1 : -1) * .random(in: 160...320) * unit, y: first.position.y + .random(in: -40...60) * unit)), speed: 520 * unit)
                }
                return
            }
            first.act(.sit, facingRight: true)
            at(5.6, 2) { first.pop(.dots); say(first, ["Thôi mưa thì mưa...", "Đời em là chuỗi ngày ướt."]) }
            guard time > 7.4 else { return }
            count = 0
            enter(other == nil ? 4 : 3)
        case 3:
            // Changes its mind.
            first.act(.sit, facingRight: victim.position.x > first.position.x)
            victim.act(.sit, facingRight: dot.x > victim.position.x)
            at(0.2, 0) { say(first, ["Ơ, nó đi rồi! Ủa nó đi đâu vậy?"]) }
            at(1.4, 1) { victim.pop(.question); say(victim, ["Khoan. Sao nhìn tui?", "Ê. Ê! Đi chỗ khác!"]) }
            guard isOver && time > 1.6 || time > 4 else { return }
            count = 0
            enter(4)
        case 4:
            victim.act(victim.mind.species == .cat ? .angry : .shock, facingRight: true)
            at(0.4, 0) { say(victim, victim.mind.species == .cat ? ["MÉO!!! NƯỚC!!!", "TUI LÀ MÈO!!! KHÔNG TẮM!!!"] : ["Á! Lạnh lạnh lạnh!", "Ướt hết lông rồi!"]) }
            at(1.7, 1) {
                victim.fx.emit(.bolt, at: CGPoint(x: victim.position.x, y: victim.position.y + 70 * scale), life: 0.35, size: 60 * scale, grow: 1.2, front: true)
                victim.flash()
                victim.jolt(-9)
                if other != nil { first.perform(once: .roll, facingRight: victim.position.x > first.position.x); say(first, ["Há há! Trời có mắt!", "Công bằng quá trời luôn!"]) }
            }
            guard time > 3.4 else { return }
            count = 0
            enter(5)
        default:
            pets.forEach { $0.act(time < 1.6 ? .sneeze : .sit, facingRight: true) }
            at(0.5, 0) { victim.fx.emit(.sparkle, at: dot, life: 0.8, size: 60 * scale, grow: 1.5, front: true) }
            at(1.7, 1) { say(victim, ["Tạnh rồi. Ai lấy khăn cho tui.", "Ngày mai tui mang dù."]) }
            if time > 3.4 { everyoneHadFun(0.1); finish() }
        }
    }

    // MARK: Statues

    private static let poses: [(Anim, Int)] = [(.beg, 3), (.dance, 4), (.howl, 7), (.pawR, 2), (.shock, 4), (.love, 5), (.box, 3), (.stretch, 5)]

    /// They sneak up on the cursor, and freeze as soon as it moves.
    private func statue() {
        let pets = actors, isWatching = now - cursorMoved < 0.9
        guard let leader = pets.first else { return finish() }
        switch step {
        case 0:
            say(leader, ["1-2-3 đứng hình! Sếp bị nha!", "Suỵt... sếp không nhìn. Tiến lên!"])
            act = 0
            pull = 0
            enter(1)
        case 1:
            for (i, pet) in pets.enumerated() {
                let key = ObjectIdentifier(pet)
                if isWatching {
                    if help[key] == nil {
                        // The pose of the moment, however uncomfortable.
                        help[key] = .random(in: 0..<CGFloat(Self.poses.count))
                        pet.jolt(-3)
                        if i == 0 { act += 1; if act == 1 || act == 3 { say(pet, [["Em là cái cây.", "Không ai nhúc nhích hết nha."], ["...", "Mỏi chân quá... đừng nhìn..."]][act == 1 ? 0 : 1]) } }
                    }
                    let pose = Self.poses[Int(help[key] ?? 0) % Self.poses.count]
                    pet.freeze(pose.0, at: pose.1, way: pet.position.x < cursor.x ? 2 : 14)
                    // One of them always wobbles.
                    if i == pets.count - 1, Int(total * 3) % 5 == 0 { every(0.4) { pet.jolt(.random(in: -2.5...2.5)); pet.pop(.drop, size: 12) } }
                } else {
                    help[key] = nil
                    let side: CGFloat = i == 0 ? -1 : 1, goal = clamp(CGPoint(x: cursor.x + side * 46 * unit, y: cursor.y - 50 * scale))
                    if pet.distance(to: goal) > 26 * unit { pet.go(to: goal, speed: 150 * unit, gait: .crawl) } else if !pet.isMoving, pet.distance(to: goal) < 40 * unit {
                        spot = pet.position
                        count = i
                        return enter(2)
                    }
                }
            }
            if time > 24 { count = -1; enter(2) }
        default:
            // Caught the user, or gave up.
            let hasWon = count >= 0
            pets.forEach { $0.act(hasWon ? .dance : .sit, facingRight: true) }
            if pull == 0 {
                pull = 1
                let winner = pets[max(count, 0)]
                if hasWon {
                    winner.burst([.crown, .star, .heart], count: 7)
                    winner.jolt(6)
                    say(winner, winner.mind.species == .cat ? ["Chạm rồi. Con trỏ này của tui.", "Tui thắng. Như mọi khi."] : ["CHẠM RỒI! Sếp thua nha!", "Bắt được chuột! Em giỏi hơn mèo!"])
                } else { winner.pop(.dots); say(winner, ["Sếp canh kỹ quá, chịu thua.", "Nghỉ! Em đứng hình tới tê chân."]) }
            }
            if time > 2.6 { everyoneHadFun(hasWon ? 0.16 : 0.08); finish() }
        }
    }

    // MARK: Magic

    private func magic() {
        guard robotPlays, let star = actors.first else { return finish() }
        let audience = actors.count > 1 ? actors[1] : nil, size = icon * 1.3
        switch step {
        case 0:
            if robot.isTransforming { time = 0; return }
            if count == 0 {
                count = 1
                spot = middle(width: 360 * unit, near: star.position)
                say(robot, ["Kính thưa quý vị và các bạn!", "Màn ảo thuật ngàn năm có một!"])
            }
            var places: [(who: Performer, at: CGPoint)] = [(robot, CGPoint(x: spot.x - 110 * unit, y: spot.y)), (star, spot)]
            if let audience { places.append((audience, CGPoint(x: spot.x + 150 * unit, y: spot.y - 6 * scale))) }
            guard gather(places) else { return }
            count = 0
            enter(1)
        case 1:
            robot.pose(time > 1.8 ? .act : .idle, facingLeft: false)
            star.act(.sit, facingRight: true, at: CGPoint(x: spot.x, y: star.position.y))
            audience?.act(.sit, facingRight: false)
            at(0.3, 0) { say(robot, star.mind.species == .cat ? ["Tôi sẽ làm con mèo này biến mất!"] : ["Tôi sẽ làm con chó này biến mất!"]) }
            at(2.0, 1) { say(robot, ["Úm ba la xì bùa!", "Hô biến! Hô thiệt!"]) }
            if time > 2 { every(0.12) { star.fx.emit(.sparkle, at: CGPoint(x: star.position.x + .random(in: -40...40) * scale, y: star.position.y + .random(in: 10...90) * scale), life: 0.5, size: 18 * scale, spin: 4, front: true) } }
            guard time > 3 else { return }
            star.burst([.dust], count: 10, speed: 130, size: 60, gravity: 0)
            from = star.position
            count = 0
            enter(2)
        case 2:
            // Gone. Only the hat is left.
            star.curtain = .greatestFiniteMagnitude
            let way = CGFloat(min(time / 5, 1))
            star.act(.idle, facingRight: true, at: CGPoint(x: from.x + (robot.position.x + 6 * scale - from.x) * way, y: from.y + (robot.position.y - from.y) * way))
            toys = [Toy(kind: .hat, position: CGPoint(x: from.x, y: from.y + size * 0.36), size: size, angle: time > 3.6 ? 0.12 * wave(22, time) : 0 as CGFloat)]
            robot.pose(time > 2.2 && time < 4.4 ? .idle : .dance, facingLeft: false)
            audience?.act(time < 1.2 ? .shock : .idle, facingRight: false)
            at(0.5, 0) { say(robot, ["Ta-da! Biến mất rồi!", "Thấy chưa! Thấy chưa!"]) }
            at(2.2, 1) { robot.pop(.question); say(robot, ["Giờ thì... hiện ra! ...Hiện ra?", "Ủa. Bài này học tới đây thôi."]) }
            at(4.0, 2) { say(audience ?? robot, ["Trả bạn cho tui! Mà thôi, khỏi.", "Hoàn tiền vé đi."]) }
            guard time > 5.4 else { return }
            count = 0
            enter(3)
        case 3:
            // Comes back from above.
            let p = CGFloat(min(time / 0.75, 1)), landing = CGPoint(x: robot.position.x + 6 * scale, y: robot.position.y)
            star.curtain = nil
            star.act(.held, facingRight: true, at: CGPoint(x: landing.x, y: landing.y))
            star.sceneLift = (1 - p * p) * min(420 * unit, max(60 * unit, area.maxY - landing.y)) + 58 * scale * p
            toys = [Toy(kind: .hat, position: CGPoint(x: from.x, y: from.y + size * 0.36), size: size)]
            at(0.05, 0) { say(star, ["Áaaaaa trần nhàaaa!", "Trả em xuốnggggg!"]) }
            guard p >= 1 else { return }
            star.sceneLift = nil
            star.act(.tumble, facingRight: true)
            star.shove(CGVector(dx: 260 * unit, dy: 0))
            star.burst([.star, .bang], count: 9, speed: 220)
            robot.jolt(-9)
            count = 0
            enter(4)
        default:
            star.act(time < 1 ? .tumble : .dizzy, facingRight: true)
            audience?.act(time > 0.6 ? .roll : .shock, facingRight: false)
            robot.pose(.idle, facingLeft: false)
            // Down over his eyes, and below what he says.
            let top = CGPoint(x: robot.position.x, y: robot.position.y + (82 + 3 * wave(9, time)) * scale - size * 0.3)
            toys = time < 2.8 ? [Toy(kind: .hat, position: top, size: size, angle: 0.25)] : []
            at(0.9, 0) { say(robot, ["Đúng như... kịch bản.", "Đó! Ảo thuật mà! Đau thiệt!"]) }
            at(2.6, 1) { say(star, ["Em thấy pate ở bên kia...", "Lần sau cho em nghỉ phép."]) }
            if time > 4.6 { everyoneHadFun(0.14); finish() }
        }
    }

    // MARK: Hiccups

    private func hiccup() {
        let pets = actors
        guard let sick = pets.first else { return finish() }
        let doctor: Performer? = pets.count > 1 ? pets[1] : robotPlays ? robot : nil
        func attend(_ next: Anim, _ pose: RobotAnim = .idle) { if let pet = doctor as? PetBrain { pet.act(next, facingRight: sick.position.x > pet.position.x) } else if doctor != nil { robot.pose(pose, facingLeft: sick.position.x < robot.position.x) } }
        /// A little hop with every one.
        func hop(_ who: PetBrain, every interval: Double) {
            let t = time.truncatingRemainder(dividingBy: interval), p = CGFloat(min(t / 0.24, 1))
            who.sceneLift = p < 1 ? 15 * scale * 4 * p * (1 - p) : nil
            if Int(time / interval) >= act { act += 1; who.jolt(6); say(who, [["Hức!", "Hức!!", "Hứ... HỨC!", "Hic!"][min(act - 1, 3)]]) }
        }
        switch step {
        case 0:
            if count == 0 { count = 1; act = 0; spot = middle(width: 260 * unit, near: sick.position) }
            var places: [(who: Performer, at: CGPoint)] = [(sick, CGPoint(x: spot.x + 50 * unit, y: spot.y))]
            if let doctor { places.append((doctor, CGPoint(x: spot.x - 60 * unit, y: spot.y))) }
            guard gather(places, speed: 260) else { return }
            count = 0
            enter(1)
        case 1:
            sick.act(.sit, facingRight: false)
            hop(sick, every: 1.25)
            attend(.sit)
            guard time > 3.9 else { return }
            sick.sceneLift = nil
            if let doctor { say(doctor, ["Nín thở đi! Nín hết cỡ!", "Hít sâu vô! Giữ! Giữ!"]) }
            enter(2)
        case 2:
            // Holds its breath, a little too well.
            let pictures = [0, 1, 2, 3, 4, 5, 6, 7], p = min(Int(max(0, time - 0.9) * 5), 7)
            sick.freeze(.balloon, at: pictures[p], way: 14)
            attend(time > 2 ? .shock : .sit, .idle)
            at(1.9, 0) { sick.pop(.dots) }
            guard time > 3.4 else { return }
            sick.burst([.dust, .bang], count: 9, speed: 240, size: 30)
            sick.jolt(-10)
            sick.shove(CGVector(dx: 300 * unit, dy: 0))
            say(sick, ["PHÙUUUU!... Hức!", "BÙM! ...Hức. Vẫn còn."])
            count = 0
            enter(3)
        case 3:
            sick.act(time < 1.3 ? .tumble : .sit, facingRight: false)
            attend(.idle)
            guard time > 2.4 else { return }
            guard let doctor else { count = 0; return enter(5) }
            // The proven cure.
            doctor.jolt(8)
            doctor.pop(.bang)
            say(doctor, ["HÙ!!!!!", "SẾP TỚI KÌA!!!", "HẾT PATE RỒI!!!"])
            enter(4)
        case 4:
            attend(time < 0.8 ? .angry : .sit, time < 0.8 ? .act : .idle)
            sick.act(time < 1.1 ? .shock : .sit, facingRight: false)
            at(0.1, 0) { sick.jolt(-8); sick.burst([.drop, .star], count: 6) }
            at(1.4, 1) { say(sick, ["...Hết rồi! Hết thiệt rồi!", "Ủa... hết nấc rồi nè!"]) }
            guard time > 3.2 else { return }
            count = 0
            act = 0
            enter(5)
        default:
            guard let doctor else {
                sick.act(.sit, facingRight: true)
                at(0.1, 0) { say(sick, ["Hết rồi! ...Hức.", "Kệ, coi như nhạc nền."]) }
                if time > 2.4 { everyoneHadFun(0.08); finish() }
                return
            }
            sick.act(time > 2.4 ? .roll : .sit, facingRight: false)
            if let pet = doctor as? PetBrain { pet.act(.sit, facingRight: true); if time > 0.7 { hop(pet, every: 1.5) } }
            else { robot.pose(.idle, facingLeft: false); at(0.7, 0) { robot.jolt(6); say(robot, ["Hức! ...Robot mà cũng nấc?!"]) }; act = 9 }
            if time > 2.6, count < 5 { count = 5; doctor.pop(.dots); (doctor as? PetBrain)?.sceneLift = nil; say(sick, ["Lây rồi! Há há!", "Tới lượt nín thở nha!"]) }
            if time > 4.6 { everyoneHadFun(0.12); finish() }
        }
    }

    // MARK: The copycat

    private static let taunts: [(line: String, anim: Anim)] = [("Nhìn em nè!", .sit), ("Ủa, nhại em hả?", .idle), ("Đừng có nhại nữa!", .angry), ("Em méc sếp đó!", .howl), ("Em dễ thương nhất nhà!", .love), ("Hai cộng hai bằng năm!", .beg)]
    private static let traps: [(line: String, slip: String)] = [("Mèo là số hai, chó là số một!", "mÈo Là Số H... khoan."), ("Mai em đi tắm!", "mAi Tui Đi T... không."), ("Pate của tui cho corgi hết!", "pAtE cỦa TuI cHo CoRgI... Ê!")]

    /// tHe wAy sOmEbOdY mOcKs.
    static func mock(_ text: String) -> String {
        var isUpper = false
        return String(text.flatMap { c -> String in guard c.isLetter else { return String(c) }; defer { isUpper.toggle() }; return isUpper ? c.uppercased() : c.lowercased() })
    }

    private func copycat() {
        guard let dog, let cat else { return finish() }
        switch step {
        case 0:
            if count == 0 { count = 1; spot = middle(width: 260 * unit, near: dog.position); act = .random(in: 0..<Self.taunts.count) }
            guard gather([(dog, CGPoint(x: spot.x - 62 * unit, y: spot.y)), (cat, CGPoint(x: spot.x + 62 * unit, y: spot.y))]) else { return }
            count = 0
            enter(1)
        case 1:
            // Four times the same, half a second later.
            let taunt = Self.taunts[(act + count) % Self.taunts.count], isLast = count == 4
            let trap = Self.traps[act % Self.traps.count]
            dog.act(isLast ? .love : taunt.anim, facingRight: true)
            if time > 1.5 { cat.act(isLast ? (time > 2.9 ? .shock : .love) : taunt.anim, facingRight: false) } else if time > 0.2, count == 0 { cat.act(.sit, facingRight: false) }
            if pull == 0 { pull = 1; dog.jolt(4); if isLast { dog.pop(.star) }; say(dog, [isLast ? trap.line : taunt.line]) }
            if pull == 1, time > 1.5 { pull = 2; cat.jolt(4); say(cat, [isLast ? trap.slip : Self.mock(taunt.line)]) }
            guard time > (isLast ? 4 : 3) else { return }
            pull = 0
            count += 1
            enter(count > 4 ? 2 : 1)
        default:
            dog.act(.dance, facingRight: true)
            cat.act(time > 1.6 ? .groom : .angry, facingRight: false)
            if pull == 0 { pull = 1; dog.burst([.crown, .star, .popper], count: 7); say(dog, ["GÀI ĐƯỢC RỒI! Há há!", "Corgi 1, mèo 0!"]) }
            if pull == 1, time > 1.9 { pull = 2; say(cat, ["Tui cố tình thua. Vì lịch sự.", "Trò này trẻ con. Tui đi đây."]) }
            if time > 4 { pull = 0; everyoneHadFun(0.13); finish() }
        }
    }

    // MARK: Fainting

    /// Lies down and waits for the user to care.
    private func drama() {
        guard let star = actors.first else { return finish() }
        let critic = actors.count > 1 ? actors[1] : nil, isCat = star.mind.species == .cat
        switch step {
        case 0:
            if count == 0 {
                count = 1
                spot = middle(width: 300 * unit, near: star.position)
                say(star, isCat ? ["Ôi... tui thấy yếu quá...", "Không ai vuốt tui... tim tui..."] : ["Ối... em thấy... choáng...", "Hai tiếng rồi không ai xoa đầu em..."])
                star.pop(.swirl)
            }
            var places: [(who: Performer, at: CGPoint)] = [(star, spot)]
            if let critic { places.append((critic, CGPoint(x: spot.x + 130 * unit, y: spot.y))) }
            guard gather(places, speed: 220, within: 4), time > 1.4 else { return }
            star.perform(once: .dead, facingRight: true)
            star.jolt(-4)
            count = 0
            enter(1)
        case 1:
            if star.isDone || time > 1.7 { star.freeze(.dead, at: [3.4, 6.6, 9.6].contains { abs(time - $0) < 0.45 } ? 18 : 12, way: 2) }
            critic?.act(time > 5 ? .lounge : .sit, facingRight: false)
            at(0.9, 0) { say(star, isCat ? ["Nói với cá... tui yêu nó...", "Mạng thứ tám... đi rồi..."] : ["Pate... để dành... cho em...", "Tắt đèn giùm em... vĩnh biệt..."]) }
            at(3.4, 1) { star.pop(.question, size: 18); say(star, ["...Có ai coi chưa?", "(hé mắt) ...sếp đâu?"]) }
            at(5.4, 2) { if let critic { say(critic, critic.mind.species == .cat ? ["Diễn 3/10. Thiếu chiều sâu.", "Té mà còn lựa chỗ êm."] : ["Trời ơi mèo xỉu! ...Lần thứ năm hôm nay.", "Có cần em hô hấp không? Không hả?"]) } }
            at(7.6, 3) { say(star, ["Xỉu nặng lắm rồi nha!", "Cần... được... vuốt..."]) }
            // The user comes to look: a miracle.
            if time > 1.6, star.distance(to: CGPoint(x: cursor.x, y: cursor.y - 30 * scale)) < 95 * unit, now - cursorMoved < 0.6 { count = 0; return enter(2) }
            if time > 11 { count = 0; enter(3) }
        case 2:
            star.act(time < 0.5 ? .shock : .love, facingRight: true)
            critic?.act(.sit, facingRight: false)
            at(0, 0) { star.jolt(8); star.burst([.heart, .star], count: 8) }
            at(0.6, 1) { star.mind.needs.love = min(1, star.mind.needs.love + 0.08); say(star, isCat ? ["Khỏi rồi. Vuốt tiếp đi, thuốc đó.", "Phép màu! Còn tám mạng!"] : ["SẾP TỚI! Em hết bệnh rồi!", "Khỏi liền! Bác sĩ sếp mát tay ghê!"]) }
            if time > 1.2, time < 3 { every(0.5) { star.pop(.heart) } }
            if time > 3.6 { everyoneHadFun(0.16); finish() }
        default:
            // Nobody came. How embarrassing.
            star.act(time < 1.6 ? .sit : .groom, facingRight: true)
            critic?.act(time < 2 ? .sit : .roll, facingRight: false)
            at(0.2, 0) { star.pop(.dots); say(star, ["...Tập kịch thôi. Tập kịch.", "Ờ... em nằm coi trần nhà thôi."]) }
            at(2.1, 1) { if let critic { say(critic, ["Há há há! Oscar cho bạn!", "Diễn lại đi, tui chưa quay!"]) } }
            if time > 4 { everyoneHadFun(0.08); finish() }
        }
    }

    // MARK: Sunglasses

    private func cool() {
        guard let star = actors.first else { return finish() }
        let fan = actors.count > 1 ? actors[1] : nil, isCat = star.mind.species == .cat
        let size = (isCat ? 56 : 50) * scale, eyes = CGPoint(x: star.position.x, y: star.position.y + 42 * scale)
        switch step {
        case 0:
            if count == 0 { count = 1; act = .random(in: 0..<3); spot = middle(width: 260 * unit, near: star.position) }
            var places: [(who: Performer, at: CGPoint)] = [(star, spot)]
            if let fan { places.append((fan, CGPoint(x: spot.x + 120 * unit, y: spot.y))) }
            guard gather(places, speed: 240) else { return }
            count = 0
            let boasts = isCat ? ["Tui vừa đẩy cái ly xuống.", "Ai mới ngủ 18 tiếng? Tui.", "Deadline hả? Chưa nghe bao giờ."] : ["Em vừa sủa thắng máy hút bụi.", "Ai mới ăn hết phần của mèo?", "Deadline hả? Em ngửi còn chưa thấy."]
            say(star, [boasts[act]])
            enter(1)
        case 1:
            // They come down very slowly.
            let p = CGFloat(min(max(time - 1.4, 0) / 2.2, 1)), high = min(190 * scale, max(70 * scale, area.maxY + 90 * scale - eyes.y))
            star.freeze(.sit, at: 0, way: 0)
            fan?.act(time > 2.4 ? .shock : .sit, facingRight: false)
            let left = 1 - p, tilt = 0.10 * wave(5, time) * left
            if time > 1.4 { toys = [Toy(kind: .shades, position: CGPoint(x: eyes.x, y: eyes.y + high * left), size: size, angle: tilt)] }
            guard p >= 1 else { return }
            star.flash()
            star.burst([.sparkle, .note], count: 8, speed: 190)
            say(star, isCat ? ["Chịu thôi. Bẩm sinh rồi.", "Khỏi vỗ tay."] : ["Ngầu chưa sếp?", "Corgi ngầu nhất phố."])
            count = 0
            enter(2)
        default:
            star.freeze(.sit, at: 0, way: 0)
            toys = [Toy(kind: .shades, position: CGPoint(x: eyes.x, y: eyes.y), size: size)]
            fan?.act(time > 2 ? .idle : .love, facingRight: false)
            every(0.45) { star.fx.emit(.note, at: CGPoint(x: star.position.x + .random(in: -46...46) * scale, y: star.position.y + 80 * scale), velocity: CGVector(dx: 0, dy: 34 * scale), life: 1, size: 18 * scale, sway: 5 * scale, front: true) }
            at(2.1, 0) { if let fan { say(fan, ["Đeo ngược rồi kìa.", "Kính đó của tui mà?", "Trong nhà mà đeo kính râm?"]) } }
            if time > 4.4 { everyoneHadFun(0.1); finish() }
        }
    }

    // MARK: Exercise

    /// For somebody who has been sitting for too long.
    private func gym() {
        let pets = actors
        guard let coach = cast.last else { return finish() }
        let you = coach === robot ? "bạn" : "sếp", me = coach === robot ? "mình" : coach === cat ? "tui" : "em"
        switch step {
        case 0:
            if count == 0 {
                count = 1
                spot = middle(width: 110 * CGFloat(cast.count) * unit, near: coach.position)
                say(coach, ["Đứng dậy tập thể dục nào \(you)!", "Giờ thể dục! Tập chung nha \(you)!"])
            }
            let left = spot.x - 50 * CGFloat(cast.count - 1) * unit
            guard gather(cast.enumerated().map { i, who in (who, CGPoint(x: left + 100 * CGFloat(i) * unit, y: spot.y)) }) else { return }
            count = 0
            enter(1)
        case 1:
            let part = min(Int(time / 3.2), 2)
            for pet in pets {
                let isLazy = pet.mind.species == .cat && pets.count > 1
                if isLazy, part > 0 { pet.act(.sleep, facingRight: true) } else { pet.act([.stretch, .beg, .dance][part], facingRight: true) }
            }
            if cast.contains(where: { $0 === robot }) { robot.pose(part == 0 ? .idle : .dance, facingLeft: false) }
            at(0.2, 0) { say(coach, ["Vươn vai nào! Hai tay lên cao!", "Một: duỗi lưng dài như \(me) nè!"]) }
            at(3.3, 1) { say(coach, ["Hai: xoay cổ. Đừng nghe tiếng rắc.", "Hai: hít vô... thở ra..."]) }
            at(4.9, 2) { if let cat, cast.count > 1, cat !== coach { say(cat, ["Tui tập môn ngủ.", "Zzz... một hai... zzz..."]) } }
            at(6.5, 3) { say(coach, ["Ba: lắc hông! Không ai nhìn đâu!", "Ba: quẩy lên cho giãn xương!"]) }
            every(1.6) { coach.pop(.note, size: 20); coach.jolt(3) }
            guard time > 9.6 else { return }
            count = 0
            enter(2)
        default:
            let glass = CGPoint(x: min(coach.position.x + 76 * unit, area.maxX + 20 * scale), y: coach.position.y + icon * 0.5 + 3 * scale * abs(wave(4, time)))
            toys = [Toy(kind: .water, position: glass, size: icon * 1.1)]
            for who in cast { who.celebrate(facingRight: true) }
            at(0.1, 0) { say(coach, ["Xong! Giờ uống miếng nước nha \(you).", "Giỏi lắm! Thưởng \(you) ly nước!"]) }
            if time > 3 { everyoneHadFun(0.12); finish() }
        }
    }
}
