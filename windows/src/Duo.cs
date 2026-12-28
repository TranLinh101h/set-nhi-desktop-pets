using System;
using System.Collections.Generic;

namespace CorgiCursor
{
    enum Game { Chase, Box, Brawl, Hug, Ambush, Race, Cuddle }

    /// Directs the corgi and the cat when they meet: chasing, boxing, a cartoon brawl, or making up.
    /// Port of SetNhi/Duo.swift; change both together. Any interference by the user ends the scene.
    sealed class Duo
    {
        enum Phase { Approach, Stare, Run, Fight, Sneak, Ready, Rest }

        static readonly Game[] AllGames = { Game.Chase, Game.Box, Game.Brawl, Game.Hug, Game.Ambush, Game.Race, Game.Cuddle };
        static readonly Trick[] Unaware = { Trick.Lounge, Trick.Groom, Trick.Dig };
        static readonly Anim[] BrawlLooks = { Anim.Tumble, Anim.Box, Anim.Held, Anim.Shock };
        static readonly FxKind[] BrawlSparks = { FxKind.Star, FxKind.Bang, FxKind.Swirl, FxKind.Sparkle };
        static readonly Random Rng = new Random();

        readonly Brain dog, cat;
        /// How well they get along, 0...1. Decides whether they rather fight or cuddle.
        public double Bond = 0.5;
        Game? game, lastGame;
        Phase phase;
        bool catIsChasing, hasSwapped;
        bool dogIsLeft = true;          // the corgi keeps whichever side it is already on
        double time;                    // in the current phase
        double pause = Rand(5, 9);
        double inviteAt, fxClock, sinceSwap;
        Vec spot;                       // middle of the fight
        Vec waypoint;
        int step;

        public Duo(Brain dog, Brain cat)
        {
            this.dog = dog;
            this.cat = cat;
        }

        static double Rand(double from, double to) { return from + Rng.NextDouble() * (to - from); }
        static bool Coin() { return Rng.Next(2) == 0; }
        static double Clamp(double x, double low, double high) { return Math.Min(Math.Max(x, low), high); }

        double Scale { get { return dog.Scale; } }
        double SpeedScale { get { return Math.Max(dog.Scale, 0.7 * dog.Density); } }
        double Distance { get { return Between(dog.Position, cat.Position); } }
        static double Between(Vec a, Vec b) { return new Vec(a.X - b.X, a.Y - b.Y).Length; }
        Brain Chaser { get { return catIsChasing ? cat : dog; } }
        Brain Runner { get { return catIsChasing ? dog : cat; } }

        /// Call before ticking the two brains.
        public void Tick(double dt)
        {
            if (game == null) { Meet(dt); return; }
            if (!dog.InScene || !cat.InScene) { Interrupted(); return; }
            time += dt;
            fxClock += dt;
            switch (phase)
            {
                case Phase.Approach:
                    // The brains need a tick to set off after being sent to their marks.
                    step++;
                    if (time > 6 || (step > 2 && !dog.IsMoving && !cat.IsMoving)) Arrive();
                    break;
                case Phase.Stare:
                    if (time > 1.25) Begin();
                    break;
                case Phase.Run: Chase(dt); break;
                case Phase.Sneak: Sneak(); break;
                case Phase.Ready: GetReady(); break;
                case Phase.Rest: Cuddle(); break;
                default:
                    if (game == Game.Race) { Race(); break; }
                    if (game == Game.Box) Box();
                    else if (game == Game.Hug) Hug();
                    else Brawl(dt);
                    break;
            }
        }

        /// How much they feel like a game right now.
        double Appeal(Game g)
        {
            double energy = Math.Min(dog.Mind.Energy, cat.Mind.Energy);
            switch (g)
            {
                case Game.Chase: return energy < 0.3 ? 0 : 1;
                case Game.Box: return energy < 0.25 ? 0 : 0.55 + 0.5 * (1 - Bond);
                case Game.Brawl: return energy < 0.25 ? 0 : 0.5 + 0.6 * (1 - Bond);
                case Game.Hug: return 0.5 + 0.4 * Bond + (Bond < 0.25 ? 0.5 : 0);
                case Game.Ambush: return energy < 0.3 ? 0 : 0.8;
                case Game.Race: return energy < 0.35 ? 0 : 0.95;
                default: return Math.Max(dog.Mind.Energy, cat.Mind.Energy) > (dog.Mind.IsNight ? 0.9 : 0.72) ? 0 : 0.7 + 1.2 * Bond;
            }
        }

        void Meet(double dt)
        {
            pause -= dt;
            if (pause > 0 || !dog.CanPlay || !cat.CanPlay) return;
            if (Distance < 250 * SpeedScale)
            {
                Game best = Game.Chase;
                double bestScore = -1;
                foreach (Game g in AllGames)
                {
                    double score = Appeal(g) * Rand(0.3, 1) * (g == lastGame ? 0.2 : 1);
                    if (score > bestScore) { best = g; bestScore = score; }
                }
                Play(best);
                return;
            }
            // Nobody came by for a while: one goes looking for the other.
            inviteAt -= dt;
            if (pause < -4 - 25 * Math.Min(dog.Mind.Fun, cat.Mind.Fun) && inviteAt <= 0)
            {
                inviteAt = 5;
                // The one that misses company more goes looking.
                bool dogSeeks = dog.Mind.Fun <= cat.Mind.Fun;
                (dogSeeks ? dog : cat).Mind.Think(dogSeeks ? "Đi tìm mèo chơi" : "Đi kiếm con chó");
                (dogSeeks ? dog : cat).Go((dogSeeks ? cat : dog).Position, 320 * SpeedScale, 90 * Scale);
            }
        }

        /// Starts a game right away, wherever they are.
        public void Play(Game next)
        {
            if (!dog.Roams || !cat.Roams || dog.IsHeld || cat.IsHeld || dog.IsCarrying) return;
            dog.EnterScene();
            cat.EnterScene();
            game = next;
            lastGame = next;
            dogIsLeft = dog.Position.X <= cat.Position.X;
            catIsChasing = Coin();
            hasSwapped = false;
            sinceSwap = 0;
            string thought = "Đang chơi: " + Title(next).ToLowerInvariant();
            dog.Mind.Think(thought);
            cat.Mind.Think(thought);
            if (next == Game.Ambush) { StartSneaking(); return; }
            Gather(next == Game.Hug ? 34 : next == Game.Cuddle ? 36 : next == Game.Race ? 40 : 62, next == Game.Cuddle ? 200 : 420);
            Enter(Phase.Approach);
        }

        public static string Title(Game g)
        {
            switch (g)
            {
                case Game.Chase: return "Rượt nhau";
                case Game.Box: return "Đấm nhau";
                case Game.Brawl: return "Vật lộn";
                case Game.Hug: return "Làm hoà";
                case Game.Ambush: return "Rình hù";
                case Game.Race: return "Chạy đua";
                default: return "Ngủ chung";
            }
        }

        void Enter(Phase next)
        {
            phase = next;
            time = 0;
            fxClock = 0;
            step = 0;
        }

        /// Sends both to their marks on either side of the point between them.
        void Gather(double gap, double speed)
        {
            spot = new Vec((dog.Position.X + cat.Position.X) / 2, (dog.Position.Y + cat.Position.Y) / 2);
            Area? area = dog.Playground;
            if (area != null)
            {
                double edge = Math.Min(gap * Scale, area.Value.Width / 2);
                spot.X = Clamp(spot.X, area.Value.MinX + edge, area.Value.MaxX - edge);
                spot.Y = Clamp(spot.Y, area.Value.MinY, area.Value.MaxY);
            }
            double fast = Math.Max(speed * SpeedScale, Distance / 1.6);
            dog.Go(Mark(dog, gap), fast);
            cat.Go(Mark(cat, gap), fast);
        }

        Vec Mark(Brain pet, double gap)
        {
            return new Vec(spot.X + ((pet == dog) == dogIsLeft ? -gap : gap) * Scale, spot.Y);
        }

        void Pose(Anim anim, double gap)
        {
            dog.Act(anim, dogIsLeft, Mark(dog, gap));
            cat.Act(anim, !dogIsLeft, Mark(cat, gap));
        }

        void Arrive()
        {
            if (game == Game.Hug)
            {
                Pose(Anim.Love, 34);
                Say(cat, "Thôi, cho ông miếng cá nè.", "Ông ngố nhưng tui thích.", "Meo... huề nha?");
                Enter(Phase.Fight);
                return;
            }
            if (game == Game.Cuddle)
            {
                Pose(Anim.Yawn, 36);
                Say(dog, "Nằm sát vô cho ấm.", "Ngủ chung nha mèo.");
                Enter(Phase.Rest);
                return;
            }
            if (game == Game.Race) { LineUp(); return; }
            Pose(Anim.Angry, 62);
            dog.Jolt(4);
            cat.Jolt(4);
            Brain first = Coin() ? dog : cat;
            if (first == dog) Say(dog, "Gâu! Nhìn gì mà nhìn?", "Ê mèo, pate của tui đâu?", "Grrr... chỗ này của em!", "Cái mặt ngố kia!");
            else Say(cat, "Khèèè! Đồ mông to!", "Nhìn cái gì, đồ chân ngắn?", "Méo! Lãnh thổ của tui!", "Chó gì mà lùn tịt vậy?");
            first.Fx.Emit(FxKind.Bang, new Vec(spot.X, spot.Y + 58 * Scale), life: 0.6, size: 30 * Scale, grow: 1.3);
            Enter(Phase.Stare);
        }

        void Begin()
        {
            if (game == Game.Chase)
            {
                if (Runner == dog) Say(dog, "Á! Mèo điên!", "Cứu em sếp ơiii!");
                else Say(cat, "Méooo! Chó dí!", "Chạy là thượng sách!");
                PickWaypoint();
                Chaser.Go(Runner.Position, 560 * SpeedScale, 40 * Scale);
                Enter(Phase.Run);
            }
            else if (game == Game.Box)
            {
                Pose(Anim.Box, 44);
                Enter(Phase.Fight);
            }
            else StartBrawl();
        }

        // ---- Chase

        void Chase(double dt)
        {
            sinceSwap += dt;
            if (Between(waypoint, Runner.Position) < 110 * SpeedScale || (!Runner.IsMoving && time > 0.4)) PickWaypoint();
            Chaser.Go(Runner.Position, (time > 6 ? 900 : 620) * SpeedScale, 40 * Scale);

            if (!hasSwapped && time > 3 && Distance < 260 * SpeedScale)
            {
                // The runner has had enough and turns around.
                hasSwapped = true;
                sinceSwap = 0;
                catIsChasing = !catIsChasing;
                if (Chaser == dog) Say(dog, "Khoan, em là chó mà!", "Giờ tới lượt em dí!");
                else Say(cat, "Ủa, sao tui phải chạy?", "Quay xe! Đứng lại!");
                Chaser.Jolt(6);
                PickWaypoint();
                return;
            }
            bool caught = hasSwapped && sinceSwap > 1.2 && Distance < 58 * Scale;
            if (!caught && time <= 11) return;
            if (Distance < 90 * Scale && Coin())
            {
                StartBrawl();
                return;
            }
            Brain tired = Runner, winner = Chaser;
            Finish();
            tired.Perform(Trick.Tumble, true);
            winner.Perform(Trick.Dance, true);
            if (winner == dog) Say(dog, "Bắt được mèo rồi!", "Chân ngắn mà lẹ nha!");
            else Say(cat, "Tui thắng! Có thưởng cá không?", "Chó gì chạy chậm rì.");
        }

        /// Somewhere far from the chaser that is not straight through it.
        void PickWaypoint()
        {
            Area? playground = Runner.Playground;
            if (playground == null) return;
            Area area = playground.Value;
            double best = double.NegativeInfinity, px = dog.Density;
            for (int i = 0; i < 10; i++)
            {
                Vec p = new Vec(Rand(area.MinX, area.MaxX), Rand(area.MinY, area.MaxY));
                double run = Between(p, Runner.Position), away = Between(p, Chaser.Position);
                double score = Math.Min(run, 600 * px) + away - (run < 220 * px ? 500 * px : 0);
                if (score > best) { best = score; waypoint = p; }
            }
            Runner.Go(waypoint, 640 * SpeedScale);
        }

        // ---- Fights

        void Box()
        {
            spot.X += Rand(-0.6, 0.6) * Scale;
            Pose(Anim.Box, 44 + Math.Sin(time * 9) * 2);
            if (fxClock > 0.17)
            {
                fxClock = 0;
                step++;
                Vec hit = new Vec(spot.X + Rand(-16, 16) * Scale, spot.Y + Rand(34, 66) * Scale);
                (step % 2 == 0 ? dog : cat).Fx.Emit(step % 3 == 0 ? FxKind.Star : FxKind.Bang, hit, new Vec(0, 30 * Scale),
                                                    life: 0.35, size: Rand(18, 30) * Scale, grow: 1.4, front: true);
                (step % 2 == 0 ? cat : dog).Jolt(-2.5);
                if (step == 5) Say(cat, "Bốp bốp bốp!", "Quyền mèo cào!", "Đỡ nè!");
            }
            if (time <= 3) return;
            bool dogWins = Coin();
            Brain winner = dogWins ? dog : cat, loser = dogWins ? cat : dog;
            double direction = (loser == dog) == dogIsLeft ? -1 : 1;
            Finish();
            loser.Fx.Emit(FxKind.Bang, new Vec(spot.X, spot.Y + 50 * Scale), life: 0.4, size: 70 * Scale, grow: 1.4, front: true);
            Bond -= 0.03;
            loser.Launch(new Vec(direction * 1150 * SpeedScale, Rand(-150, 350) * dog.Density));
            winner.Perform(Trick.Dance, true);
            if (dogWins) Say(dog, "Vô địch hạng chân ngắn!", "Còn ai nữa không?");
            else Say(cat, "Mèo thắng! Meo!", "Tui nhắm mắt cũng thắng.");
        }

        void StartBrawl()
        {
            spot = new Vec((dog.Position.X + cat.Position.X) / 2, (dog.Position.Y + cat.Position.Y) / 2);
            dogIsLeft = dog.Position.X <= cat.Position.X;
            Say(dog, "Gâu gâu gâu!", "Buông cái tai em ra!", "Cắn cái đuôi nè!");
            game = Game.Brawl;
            Enter(Phase.Fight);
        }

        /// The classic dust ball with paws and heads popping out of it.
        void Brawl(double dt)
        {
            double t = time;
            Area? area = dog.Playground;
            if (area != null) spot.X = Clamp(spot.X + Math.Sin(t * 3.1) * 70 * Scale * dt, area.Value.MinX, area.Value.MaxX);
            int beat = (int)(t / 0.22);
            double swing = (dogIsLeft ? -1 : 1) * Math.Cos(t * 13) * 26 * Scale, bounce = Math.Sin(t * 17) * 12 * Scale;
            dog.Act(BrawlLooks[beat % 4], beat % 2 == 0, new Vec(spot.X + swing, spot.Y + bounce));
            cat.Act(BrawlLooks[(beat + 2) % 4], beat % 2 == 1, new Vec(spot.X - swing, spot.Y - bounce));
            if (fxClock > 0.03)
            {
                fxClock = 0;
                step++;
                foreach (Brain pet in new[] { dog, cat })
                {
                    double a = Rand(0, 2 * Math.PI), r = Rand(12, 46) * Scale;
                    pet.Fx.Emit(FxKind.Dust, new Vec(spot.X + Math.Cos(a) * r * 1.3, spot.Y + 30 * Scale + Math.Sin(a) * r * 0.8),
                                new Vec(Math.Cos(a) * 40 * Scale, Math.Sin(a) * 30 * Scale), life: 0.45, size: Rand(58, 92) * Scale, grow: 1.2, spin: Rand(-2, 2), front: true);
                }
                if (step % 6 == 0)
                {
                    double a = Rand(0.2, 2.9);
                    dog.Fx.Emit(BrawlSparks[Rng.Next(BrawlSparks.Length)], new Vec(spot.X + Math.Cos(a) * 40 * Scale, spot.Y + 40 * Scale),
                                new Vec(Math.Cos(a) * 190 * Scale, Math.Sin(a) * 190 * Scale), gravity: 300 * Scale, life: 0.7, size: Rand(18, 28) * Scale, spin: 5, front: true);
                }
                if (step == 40) Say(cat, "Méoooo! Lông tui!", "Khèèè! Buông ra!", "Cắn nhầm đuôi tui rồi!");
            }
            if (t <= 2.9) return;
            double side = dogIsLeft ? -1 : 1;
            Bond -= 0.04;
            Finish();
            dog.Launch(new Vec(side * 950 * SpeedScale, Rand(-200, 300) * dog.Density));
            cat.Launch(new Vec(-side * 950 * SpeedScale, Rand(-200, 300) * dog.Density));
            Say(Coin() ? dog : cat, "Hoà! Mai đánh tiếp.", "Ai thắng vậy?", "Nghỉ giải lao.");
        }

        void Hug()
        {
            Pose(Anim.Love, 34);
            if (fxClock > 0.2)
            {
                fxClock = 0;
                step++;
                dog.Fx.Emit(FxKind.Heart, new Vec(spot.X + Rand(-40, 40) * Scale, spot.Y + 60 * Scale), new Vec(0, 46 * Scale),
                            life: 1.3, size: Rand(14, 26) * Scale, sway: 6 * Scale);
                if (step == 8) Say(dog, "Huề! Mà pate vẫn của em.", "Ông mèo thơm ghê.", "Bạn thân từ nay nha.");
            }
            if (time <= 3.2) return;
            Bond += 0.05;
            Finish();
        }

        // ---- Ambush

        /// The cat creeps up on the corgi, which has no idea.
        void StartSneaking()
        {
            double side = cat.Position.X < dog.Position.X ? -1 : 1;
            dogIsLeft = side > 0;
            Trick pastime = Unaware[Rng.Next(Unaware.Length)];
            dog.Act(pastime == Trick.Lounge ? Anim.Lounge : pastime == Trick.Groom ? Anim.Groom : Anim.Dig, side < 0, dog.Position);
            Say(cat, "Suỵt...", "Nó chưa thấy tui...", "Hí hí...");
            Enter(Phase.Sneak);
        }

        void Sneak()
        {
            double side = cat.Position.X < dog.Position.X ? -1 : 1;
            if (step == 0)
            {
                // From far away it first trots closer.
                bool far = Distance > 330 * SpeedScale;
                cat.Go(new Vec(dog.Position.X + side * 74 * Scale, dog.Position.Y), (far ? 420 : 105) * SpeedScale, 0, !far);
                if ((time <= 0.3 || cat.IsMoving) && Distance >= 82 * Scale && time <= 14) return;
                step = 1;
                time = 0;
                cat.Act(Anim.Crawl, side < 0, cat.Position);
                return;
            }
            if (step == 1)
            {
                // Wiggles before the jump.
                if (time <= 0.7) return;
                step = 2;
                time = 0;
                spot = cat.Position;
                Say(cat, "HÙ!", "MÉOOO! HÙ!", "Bắt được rồi!");
                cat.Jolt(-5);
                return;
            }
            if (step == 2)
            {
                double p = Math.Min(time / 0.34, 1), end = dog.Position.X + side * 34 * Scale;
                cat.Act(Anim.Box, side < 0, new Vec(spot.X + (end - spot.X) * p, spot.Y + (dog.Position.Y - spot.Y) * p + 40 * Scale * 4 * p * (1 - p)));
                if (p < 1) return;
                step = 3;
                time = 0;
                dog.Act(Anim.Shock, side > 0, dog.Position);
                dog.Jolt(-7);
                for (int i = 0; i < 5; i++)
                    dog.Fx.Emit(FxKind.Drop, new Vec(dog.Position.X, dog.Position.Y + 60 * Scale), new Vec((i - 2) * 70 * Scale, 130 * Scale),
                                gravity: 320 * Scale, life: 0.7, size: 14 * Scale);
                return;
            }
            if (time <= 0.8) return;
            Bond -= 0.03;
            if (Rng.Next(3) == 0)
            {
                Say(dog, "Hết hồn! Đứng tim em!", "Chơi kỳ quá nha!");
                Finish();
                cat.Perform(Trick.Roll, true);
                return;
            }
            // Revenge.
            game = Game.Chase;
            catIsChasing = false;
            hasSwapped = true;
            sinceSwap = 0;
            Say(dog, "Đứng lại đó!", "Mày tới số rồi mèo!");
            PickWaypoint();
            Enter(Phase.Run);
        }

        // ---- Race

        void LineUp()
        {
            Area? playground = dog.Playground;
            if (playground == null) { Finish(); return; }
            Area area = playground.Value;
            // Towards the side with more room, one lane each.
            bool right = spot.X < (area.MinX + area.MaxX) / 2;
            dog.Act(Anim.Crawl, right, dog.Position);
            cat.Act(Anim.Crawl, right, cat.Position);
            waypoint = new Vec(right ? area.MaxX : area.MinX, Clamp(spot.Y, area.MinY + 30 * Scale, area.MaxY));
            Say(dog, "Một... hai...", "Vào chỗ... sẵn sàng...", "Ai thua giặt đồ!");
            Enter(Phase.Ready);
        }

        void GetReady()
        {
            if (time <= 1.5) return;
            Say(cat, "CHẠY!", "Ba! Méo!");
            // Neither knows who is faster today.
            double edge = Rand(-70, 70);
            Area? area = dog.Playground;
            double lane = waypoint.Y - 30 * Scale;
            if (area != null) lane = Math.Max(lane, area.Value.MinY);
            dog.Go(new Vec(waypoint.X, lane), (640 + edge) * SpeedScale);
            cat.Go(waypoint, (640 - edge) * SpeedScale);
            Enter(Phase.Fight);
        }

        void Race()
        {
            if (time <= 0.4) return;
            bool dogDone = !dog.IsMoving, catDone = !cat.IsMoving;
            if (!dogDone && !catDone && time <= 9) return;
            bool dogWins = dogDone == catDone ? Coin() : dogDone;
            Bond += 0.01;
            Finish();
            (dogWins ? dog : cat).Perform(Trick.Dance, true);
            (dogWins ? cat : dog).Perform(Trick.Roll, true);
            if (dogWins) Say(dog, "Chân ngắn vô địch!", "Về nhất! Pate đâu?");
            else Say(cat, "Tui còn chưa chạy hết sức.", "Nhất! Cá đâu?");
        }

        // ---- Cuddle

        void Cuddle()
        {
            if (step == 0)
            {
                if (time <= 1.5) return;
                step = 1;
                time = 0;
                Pose(Anim.Sleep, 36);
                return;
            }
            // Breathing, dreaming, now and then a heart.
            if (fxClock > 1.6)
            {
                fxClock = 0;
                step++;
                Brain sleeper = step % 2 == 0 ? dog : cat;
                sleeper.Fx.Emit(step % 5 == 0 ? FxKind.Heart : FxKind.Zzz, new Vec(sleeper.Position.X + 14 * Scale, sleeper.Position.Y + 46 * Scale),
                                new Vec(8 * Scale, 24 * Scale), life: 2, size: 18 * Scale, grow: 1.4, sway: 5 * Scale);
            }
            bool rested = Math.Min(dog.Mind.Energy, cat.Mind.Energy) > 0.75;
            if (time <= 45 && !(rested && time > 14)) return;
            Bond += 0.05;
            Finish();
            dog.Perform(Trick.Stretch, true);
            cat.Perform(Trick.Stretch, true);
            Say(cat, "Ông ngáy to quá.", "Ấm ghê. Mai ngủ tiếp.");
        }

        // ---- Ending

        void Finish()
        {
            game = null;
            Bond = Clamp(Bond + (0.5 - Bond) * 0.08, 0, 1);
            pause = Rand(12, 26);
            inviteAt = 0;
            dog.LeaveScene();
            cat.LeaveScene();
        }

        /// One of them was taken away by the user.
        void Interrupted()
        {
            bool dogLeft = dog.InScene, catLeft = cat.InScene;
            Finish();
            if (dogLeft) Say(dog, "Ơ, đang chơi mà!", "Trả mèo cho em!");
            else if (catLeft) Say(cat, "Ủa, con chó đâu rồi?", "Tui thắng vì nó bỏ cuộc.");
        }

        /// Only one of them talks at a time, so the bubbles never cover each other.
        void Say(Brain pet, params string[] lines)
        {
            (pet == dog ? cat : dog).OnHush();
            pet.OnSay(lines[Rng.Next(lines.Length)]);
        }
    }
}
