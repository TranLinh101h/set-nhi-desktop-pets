using System;
using System.Collections.Generic;

namespace CorgiCursor
{
    /// Things the user does on the computer that a pet can react to. See Watcher.cs.
    enum HappeningKind { DragStarted, DragEnded, Keys, Copied, BusyMachine, AppOpened, AppClosed, DiskAdded, DiskRemoved, PluggedIn, Unplugged, BatteryLow, WokeUp }

    enum AppKind { Browser, Code, Music, Chat, Game, Art, Office, Other }

    sealed class Happening
    {
        public readonly HappeningKind Kind;
        public bool Files;      // drags
        public int Count;       // key presses, never which ones
        public AppKind App;
        public string Name = "";
        public Happening(HappeningKind kind) { Kind = kind; }
    }

    /// Something drawn with the pet: a file in its mouth or a keyboard under its paws.
    sealed class Prop
    {
        public FxKind Kind;
        public Vec Position;
        public double Size, Angle;
        public bool Behind;
    }

    /// A rectangle with y pointing up.
    struct Area
    {
        public double MinX, MinY, MaxX, MaxY;
        public Area(double minX, double minY, double maxX, double maxY) { MinX = minX; MinY = minY; MaxX = maxX; MaxY = maxY; }
        public double Width { get { return MaxX - MinX; } }
        public double Height { get { return MaxY - MinY; } }

        /// Distance from a point to the rectangle, 0 inside.
        public double Gap(Vec p)
        {
            return new Vec(Math.Max(Math.Max(MinX - p.X, 0), p.X - MaxX), Math.Max(Math.Max(MinY - p.Y, 0), p.Y - MaxY)).Length;
        }
    }

    /// Movement and behaviour of one pet. Port of SetNhi/PetBrain.swift; change both together.
    /// Units are physical pixels with y pointing up (the overlay negates y); Scale includes the display DPI,
    /// Density is the DPI factor alone and turns speeds given in points into pixels.
    sealed class Brain
    {
        // Output
        public Vec Position;
        public double Lift { get; private set; }
        public double Squash { get; private set; }
        public double Lean { get; private set; }
        public Anim Anim { get; private set; }
        public int Frame { get; private set; }
        public int Direction { get; private set; }
        public bool TrickMirrored { get; private set; }
        public bool IsMoving { get; private set; }
        public Trick Trick { get; private set; }
        public bool IsCarrying { get; private set; }    // following a file drag
        public bool IsHeld { get; private set; }        // picked up with the mouse
        public bool InScene { get; private set; }       // Duo decides what happens
        public readonly FxSystem Fx = new FxSystem();
        public readonly Mind Mind;
        /// Carried in the mouth instead of a dragged file, e.g. the ball.
        public FxKind? Mouthful;
        public int? Perch { get; private set; }         // id of the window it sits on
        List<Ledge> ledges = new List<Ledge>();

        // Settings
        public double Scale = 1, Density = 1;
        public List<Area> Areas = new List<Area>();     // usable part of each screen
        public Action OnHush = delegate { };
        public bool AutoTricks = true;
        public Action<string> OnSay = delegate { };

        bool roams = true;
        /// Free: strolls around Areas by itself. Otherwise it chases the cursor.
        public bool Roams
        {
            get { return roams; }
            set
            {
                if (roams == value) return;
                roams = value;
                goal = null;
                if (IsMoving) Halt();
            }
        }

        static readonly Random Rng = new Random();
        readonly Lines lines;
        public Lines Voice { get { return lines; } }
        Vec velocity;
        double clock, turnClock, restTime;
        double nextTrick = Rand(8, 16);
        Trick lastAuto = Trick.None;
        double nextSnore, peakSpeed, windUp, dustClock;
        readonly List<double> clickTimes = new List<double>();
        double now, squashVelocity, leanVelocity, fallSpeed;

        // Roaming
        Vec? goal;
        enum Gait { Normal, Crawl }
        enum Arrival { Nothing, Sleep, Lounge, Jump }
        Gait gait;
        Arrival onArrival;
        int jumpId;                                     // window for Arrival.Jump
        double bend;                                    // how far the path swings out, in radians
        double pauseAt = -1;                            // stops to look around when this close to the goal
        Vec? unfinishedGoal;                            // walk to resume after looking around
        double unfinishedSpeed;
        Gait unfinishedGait;
        Arrival unfinishedThen;
        double trickLength;
        Vec leapFrom, leapTo;
        double leapHeight, leapLength, fallTo;
        bool leaps, leapsToWindow, sleepsNext, findsSnack, sulksAfterThrow, sulksNext;
        double goalGap, topSpeed = 2000, nextWalk = Rand(2, 4), napUntil;

        // Held by the mouse
        Vec grip, handVelocity;

        // Reactions to the machine
        Happening pending;
        double pendingUntil;
        readonly Dictionary<string, double> lastSaid = new Dictionary<string, double>();
        double typingUntil = -10, typingSince;
        int keyCount;
        bool leftPawNext = true, isSniffing, hasFile;

        // Current trick
        double trickTime, fxClock, popLift;
        Vec trickOrigin, trickCursor;
        int trickPhase;

        // Cursor watching
        Vec cursor;
        double cursorMovedAt = -10, strokeDirection, strokeLength;
        readonly List<double> strokes = new List<double>();

        double StopRadius { get { return 62 * Scale; } }
        double StartRadius { get { return 100 * Scale; } }
        bool Follows { get { return !roams || IsCarrying; } }
        static bool IsCalmTrick(Trick t)
        {
            return t == Trick.Groom || t == Trick.Lounge || t == Trick.Dig || t == Trick.Beg || t == Trick.Yawn || t == Trick.Stretch;
        }

        /// Nothing going on that must not be interrupted.
        bool IsFree { get { return Trick == Trick.None || IsPawing || IsCalmTrick(Trick); } }
        bool IsPawing { get { return Trick == Trick.PawL || Trick == Trick.PawR; } }
        double SpeedScale { get { return Math.Max(Scale, 0.7 * Density); } }
        double Side { get { return TrickMirrored ? -1 : 1; } }
        Vec Head { get { return new Vec(Position.X, Position.Y + Lift + 62 * Scale); } }

        public bool IsLively
        {
            get
            {
                return IsMoving || (Trick != Trick.None && Trick != Trick.Lounge && Trick != Trick.Sulk) || IsCarrying || IsHeld || InScene || now < typingUntil || Lift > 0 || Fx.Particles.Count > 0 || now - cursorMovedAt < 0.4
                    || Math.Abs(Squash - 1) > 0.004 || Math.Abs(squashVelocity) > 0.05
                    || Math.Abs(Lean) > 0.003 || Math.Abs(leanVelocity) > 0.03;
            }
        }

        public Brain(Vec position, Species species)
        {
            lines = species == Species.Cat ? Lines.Cat : Lines.Corgi;
            Mind = new Mind(species);
            Position = position;
            cursor = position;
            Squash = 1;
        }

        static double Rand(double from, double to) { return from + Rng.NextDouble() * (to - from); }
        static bool Coin() { return Rng.Next(2) == 0; }
        static double Clamp(double x, double low, double high) { return Math.Min(Math.Max(x, low), high); }

        // ---- Input

        public void Click(bool left)
        {
            if (IsCarrying || IsHeld || InScene) return;
            // A free pet only cares about clicks close by.
            if (roams && new Vec(cursor.X - Position.X, cursor.Y - Position.Y).Length > 200 * Scale) return;
            clickTimes.RemoveAll(t => now - t >= 1.6);
            clickTimes.Add(now);
            if (clickTimes.Count >= 7)
            {
                clickTimes.Clear();
                Say(lines.SpamClick);
                Perform(Coin() ? Trick.PlayDead : Trick.Poke, true);
                return;
            }
            if (IsMoving) return;
            if (IsFree && new Vec(cursor.X - Position.X, cursor.Y - Position.Y - 34 * Scale).Length < 38 * Scale)
            {
                Say(lines.Poke);
                Perform(Trick.Poke, true);
                return;
            }
            if (!IsFree || Perch != null) return;
            restTime = 0;
            if (Direction > 4 && Direction < 12) Direction = Direction <= 8 ? 2 : 14;
            Start(left ? Trick.PawL : Trick.PawR);
            if (Rng.Next(14) == 0) Say(lines.Click);
        }

        public void Greet(int hour)
        {
            Say(hour < 5 ? lines.Night : hour < 11 ? lines.Morning : hour < 14 ? lines.Noon : hour < 22 ? lines.Hello : lines.Night);
            Kick(3);
            Burst(FxKind.Sparkle, 5, 90, 16, 60);
        }

        public void Perform(Trick next, bool silent = false)
        {
            IsMoving = false;
            velocity = new Vec();
            goal = null;
            if (next != Trick.Poke && next != Trick.Sleep) Perch = null;
            InScene = false;
            foreach (TrickItem item in Tricks.Menu)
                if (item.Trick == next) Mind.Think("Đang diễn trò: " + item.Title);
            if (next == Trick.Sleep)
            {
                EndTrick();
                restTime = 1000;
                napUntil = double.PositiveInfinity;
                return;
            }
            restTime = 5;
            TrickMirrored = Direction == 0 || Direction == 8 ? Coin() : Direction > 8;
            Start(next);
            string[] said;
            if (!silent && lines.ForTrick.TryGetValue(next, out said)) Say(said);
        }

        // ---- Picking up

        /// Whether a point is on the pet, for the mouse.
        public bool IsTouching(Vec point)
        {
            double x = (point.X - Position.X) / Math.Max(46 * Scale, 20 * Density);
            double y = (point.Y - Position.Y - Lift - 36 * Scale) / Math.Max(44 * Scale, 20 * Density);
            return x * x + y * y < 1;
        }

        /// Clicked on directly (without dragging).
        public void Touch()
        {
            if (IsHeld || IsCarrying || Trick == Trick.Leap || Trick == Trick.Fall) return;
            if (Trick == Trick.Sulk) { Say(lines.Sulk); Kick(-2); return; }
            Say(Anim == Anim.Sleep ? lines.Wake : lines.Poke);
            Perform(Trick.Poke, true);
        }

        public void PickUp()
        {
            if (IsHeld || IsCarrying) return;
            // Taken out of the way; remember not to come back here for a while.
            if (!InScene) Mind.WasTaken(Position, 160 * Density);
            EndTrick();
            Halt();
            Perch = null;
            leaps = false;
            unfinishedGoal = null;
            InScene = false;
            Mind.Think("Đang bị xách đi");
            IsHeld = true;
            restTime = 0;
            fallSpeed = 0;
            handVelocity = new Vec();
            grip = new Vec(Position.X - cursor.X, Position.Y + Lift + Scruff * Scale - cursor.Y);
            Lift = 0;
            Play(Anim.Held);
            Kick(5);
            Talk(lines.Held, "held", 5);
        }

        public void LetGo()
        {
            if (!IsHeld) return;
            IsHeld = false;
            restTime = 0;
            nextWalk = Rand(10, 18); // stay for a while where it was put
            double speed = handVelocity.Length / Density;
            if (speed > 1300)
            {
                double limit = Math.Min(1, 2600 / speed);
                TrickMirrored = handVelocity.X < 0;
                Start(Trick.Thrown);
                velocity = new Vec(handVelocity.X * limit, handVelocity.Y * limit);
                Say(lines.Thrown);
                sulksAfterThrow = Mind.WasThrown();
                Mind.Think("Đang bay");
                return;
            }
            Mind.WasPut(new Vec(Position.X, Position.Y - 24 * Scale), 160 * Density);
            Mind.Think("Ngắm chỗ mới");
            // Dangling feet are a little above the ground.
            Lift = 24 * Scale;
            Position.Y -= Lift;
            Play(Anim.Idle);
            Talk(lines.PutDown, "putDown", 8);
        }

        /// Height of the point where the cursor holds the pet.
        const double Scruff = 84;

        void Hang(double dt, Vec before)
        {
            if (dt > 0)
            {
                double blend = 1 - Math.Exp(-dt * 18);
                handVelocity.X += ((cursor.X - before.X) / dt - handVelocity.X) * blend;
                handVelocity.Y += ((cursor.Y - before.Y) / dt - handVelocity.Y) * blend;
            }
            double fade = Math.Exp(-dt * 14), length = Scruff * Scale;
            grip.X *= fade;
            grip.Y *= fade;
            // The scruff stays at the cursor while the body swings below it.
            Position = new Vec(cursor.X + grip.X + Math.Sin(Lean) * length, cursor.Y + grip.Y - Math.Cos(Lean) * length);
        }

        // ---- Roaming

        Area Usable(Area a)
        {
            double x = Math.Min(56 * Scale, a.Width / 3), top = Math.Min(96 * Scale, a.Height / 3);
            return new Area(a.MinX + x, a.MinY + 8, a.MaxX - x, a.MaxY - top);
        }

        /// Where the pet may walk on its current screen.
        public Area? Playground
        {
            get
            {
                Area? best = null;
                foreach (Area a in Areas)
                {
                    Area u = Usable(a);
                    if (best == null || u.Gap(Position) < best.Value.Gap(Position)) best = u;
                }
                return best;
            }
        }

        /// Counts down to the next decision.
        void Decide(double dt)
        {
            Area? here = Playground;
            if (!roams || IsCarrying || here == null) return;
            Area home = here.Value;
            nextWalk -= dt;
            if (Perch == null && home.Gap(Position) > 1)
            {
                // Off the screen, e.g. after a display was unplugged: come back first.
                nextWalk = Math.Min(nextWalk, 1);
                if (nextWalk <= 0) { nextWalk = 3; SetGoal(Spot(home, double.PositiveInfinity), 700 * SpeedScale); }
                return;
            }
            if (nextWalk > 0) return;
            if (unfinishedGoal != null)
            {
                // Looked around long enough, walk on.
                Vec to = unfinishedGoal.Value;
                unfinishedGoal = null;
                SetGoal(to, unfinishedSpeed, unfinishedGait, unfinishedThen);
                return;
            }
            nextWalk = Rand(1.5, 5);
            if (Perch != null)
            {
                foreach (Ledge ledge in ledges)
                    if (ledge.Id == Perch) { LiveOn(ledge, home); return; }
            }
            CarryOut(Mind.Choose(AutoTricks, ReachableLedges(home).Count > 0), home);
        }

        void CarryOut(Errand errand, Area home)
        {
            double unit = SpeedScale, slow = Math.Max(Scale, 0.5 * Density);
            bool cat = Mind.Species == Species.Cat, tired = Mind.Energy < 0.35;
            switch (errand)
            {
                case Errand.Stroll:
                    Mind.Think(tired ? "Lững thững vì mệt" : "Đang đi dạo");
                    SetGoal(Spot(home, Math.Max(480 * Scale, 300 * Density)), (tired ? Rand(60, 85) : Rand(90, 160)) * slow, wanders: true);
                    break;
                case Errand.Sprint:
                    Mind.Think("Đang chạy cho đã chân");
                    Area area = Areas.Count > 1 && Rng.Next(4) == 0 ? Usable(Areas[Rng.Next(Areas.Count)]) : home;
                    SetGoal(Spot(area, double.PositiveInfinity), Rand(480, 820) * unit, wanders: true);
                    break;
                case Errand.Sniff:
                    Mind.Think(cat ? "Đang rình cái gì đó" : "Đang lần theo mùi lạ");
                    SetGoal(Spot(home, Math.Max(360 * Scale, 240 * Density)), Rand(55, 80) * slow, Gait.Crawl, wanders: true);
                    break;
                case Errand.Patrol:
                    Mind.Think("Đi tuần quanh màn hình");
                    SetGoal(new Vec(Position.X < (home.MinX + home.MaxX) / 2 ? home.MaxX : home.MinX, home.MinY + Rand(0, 20)), 230 * unit);
                    break;
                case Errand.Perch:
                    List<Ledge> choices = ReachableLedges(home);
                    if (choices.Count == 0) return;
                    Ledge ledge = choices[Rng.Next(choices.Count)];
                    Mind.Think("Muốn leo lên cửa sổ");
                    double x = Clamp(Clamp(Position.X, ledge.From + 50 * Scale, ledge.To - 50 * Scale), home.MinX, home.MaxX);
                    jumpId = ledge.Id;
                    SetGoal(new Vec(x, Math.Max(home.MinY, ledge.Y - Rand(90, 190) * Scale)), 260 * unit, Gait.Normal, Arrival.Jump);
                    break;
                case Errand.GoHome:
                    if (Mind.Favorite == null || home.Gap(Mind.Favorite.Value) >= 1) return;
                    Mind.Think("Về chỗ quen");
                    SetGoal(Mind.Favorite.Value, Rand(110, 170) * slow, Gait.Normal, Arrival.Lounge, true);
                    break;
                case Errand.Nap:
                    Mind.Think("Tìm chỗ ngủ");
                    Vec bed = new Vec(Position.X < (home.MinX + home.MaxX) / 2 ? home.MinX : home.MaxX, home.MinY);
                    if (Mind.Favorite != null && home.Gap(Mind.Favorite.Value) < 1 && Mind.Rate(Mind.Favorite.Value, ActiveCursor, 180 * unit) > -0.4) bed = Mind.Favorite.Value;
                    SetGoal(bed, Rand(80, 120) * slow, Gait.Normal, Arrival.Sleep);
                    break;
                case Errand.Yawn: Pass(Trick.Yawn, "Buồn ngủ quá", 0); break;
                case Errand.Lounge: Pass(Trick.Lounge, "Nằm chơi", Rand(7, 18)); break;
                case Errand.Groom: Pass(Trick.Groom, cat ? "Liếm lông cho đẹp" : "Ngứa tai quá", Rand(2.5, 5)); break;
                case Errand.Dig: Pass(Trick.Dig, cat ? "Đang nhồi bột" : "Đang đào kho báu", Rand(2.5, 4.5)); break;
                case Errand.Beg:
                    Say(lines.Hungry);
                    Pass(Trick.Beg, "Đói bụng, đang xin ăn", 5);
                    break;
                case Errand.Snack:
                    // Nobody feeds it, so it looks after itself.
                    findsSnack = true;
                    Pass(Trick.Dig, "Tự đi kiếm đồ ăn", 3);
                    break;
                case Errand.Trick:
                    Trick next;
                    do next = Tricks.Menu[Rng.Next(Tricks.Menu.Length)].Trick;
                    while (next == Trick.Sleep || next == Trick.Eat || next == Trick.Zoomies || next == lastAuto);
                    lastAuto = next;
                    Perform(next);
                    break;
                case Errand.Zoomies: Perform(Trick.Zoomies); break;
                case Errand.Chat:
                    Say(Mind.Food < 0.3 ? lines.Hungry : Mind.Fun < 0.3 ? lines.Bored : Mind.Energy < 0.3 ? lines.Sleepy : lines.Idle);
                    Kick(2);
                    break;
            }
        }

        /// Life on top of a window.
        void LiveOn(Ledge ledge, Area home)
        {
            int dice = Rng.Next(13);
            if (dice < 3)
            {
                Mind.Think("Đi trên mép cửa sổ");
                double low = ledge.From + 44 * Scale;
                SetGoal(new Vec(Rand(low, Math.Max(low, ledge.To - 44 * Scale)), ledge.Y), Rand(60, 110) * Math.Max(Scale, 0.5 * Density));
            }
            else if (dice < 5) Pass(Trick.Lounge, "Nằm trên cao ngắm cảnh", Rand(8, 16));
            else if (dice == 5) Pass(Trick.Groom, "Chải chuốt trên cao", 3);
            else if (dice == 6)
            {
                Say(lines.Perched);
                Kick(2);
            }
            else if (dice == 7 && Mind.Energy < 0.5)
            {
                restTime = 46;
                napUntil = now + Rand(15, 30);
                Mind.Think("Ngủ trên cửa sổ");
            }
            else JumpDown(home);
        }

        void JumpDown(Area home)
        {
            Mind.Think("Nhảy xuống");
            double side = Coin() ? 1 : -1;
            Hop(new Vec(Clamp(Position.X + side * Rand(60, 150) * Scale, home.MinX, home.MaxX), Math.Max(home.MinY, Position.Y - Rand(110, 260) * Scale)), 34 * Scale, false);
        }

        /// Windows high enough to sit on with room for the pet above, and not too narrow.
        List<Ledge> ReachableLedges(Area home)
        {
            return ledges.FindAll(l => l.Y < home.MaxY && l.Y > home.MinY + 60 * Scale && l.To - l.From > 120 * Scale && l.To > home.MinX && l.From < home.MaxX);
        }

        /// New positions of the window edges. Keeps a perched pet on its window, and drops it when the window is gone.
        public void SetLedges(List<Ledge> next)
        {
            List<Ledge> old = ledges;
            ledges = next;
            if (Perch == null || Trick == Trick.Leap || IsHeld) return;
            int at = next.FindIndex(l => l.Id == Perch), was = old.FindIndex(l => l.Id == Perch);
            if (at < 0) { Drop(); return; }
            Ledge ledge = next[at];
            if (was >= 0)
            {
                double dx = ledge.WindowX - old[was].WindowX, dy = ledge.Y - old[was].Y, moved = new Vec(dx, dy).Length;
                Position.X += dx;
                if (goal != null) goal = new Vec(goal.Value.X + dx, ledge.Y);
                if (moved > 1)
                {
                    velocity = new Vec();
                    leanVelocity += Clamp(dx / (60 * Scale), -1, 1) * 2.2;
                    // Pulled away too fast to hold on.
                    if (moved > 260 * Scale) { Drop(); return; }
                    if (moved > 12 * Scale) Talk(lines.Ride, "ride", 12);
                }
            }
            Position.Y = ledge.Y;
            if (Position.X >= ledge.From - 10 * Scale && Position.X <= ledge.To + 10 * Scale) return;
            // Another window covers this part now.
            Area? home = Playground;
            if (home != null) JumpDown(home.Value);
            else Drop();
        }

        void Drop()
        {
            if (Trick != Trick.None) EndTrick();
            Halt();
            Perch = null;
            unfinishedGoal = null;
            restTime = 0;
            Area? home = Playground;
            double floor = home != null ? home.Value.MinY : Position.Y - 300 * Density;
            fallTo = Math.Min(Position.Y, floor + Rand(0, 50) * Scale);
            fallSpeed = 0;
            Start(Trick.Fall);
            Say(lines.Falling);
            Mind.Think("Té rồi!");
        }

        void KeepFalling(double dt)
        {
            fallSpeed += 2300 * Scale * dt;
            Position.Y -= fallSpeed * dt;
            if (Position.Y > fallTo) return;
            Position.Y = fallTo;
            Dust(6);
            bool hard = fallSpeed > 500 * Scale, cat = Mind.Species == Species.Cat;
            fallSpeed = 0;
            Kick(hard ? -9 : -5);
            if (cat || !hard)
            {
                // Cats land on their feet.
                EndTrick();
                Say(cat ? lines.Landed : lines.PutDown);
            }
            else Start(Trick.Dizzy);
            nextWalk = Rand(2, 4);
        }

        /// Jumps in an arc.
        void Hop(Vec to, double height, bool ontoWindow)
        {
            if (Trick != Trick.None) EndTrick();
            Halt();
            Perch = null;
            leaps = true;
            leapsToWindow = ontoWindow;
            leapFrom = Position;
            leapTo = to;
            leapHeight = height;
            leapLength = 0.34 + new Vec(to.X - Position.X, to.Y - Position.Y).Length / Scale / 900;
            Direction = DirectionOf(to.X - Position.X, (to.Y - Position.Y) * 0.4);
            Kick(-5);
            Start(Trick.Leap);
        }

        void FlyOn()
        {
            if (!leaps) { EndTrick(); return; }
            double p = Math.Min(trickTime / leapLength, 1);
            Position = new Vec(leapFrom.X + (leapTo.X - leapFrom.X) * p, leapFrom.Y + (leapTo.Y - leapFrom.Y) * p);
            Lift = leapHeight * 4 * p * (1 - p);
            if (p < 1) return;
            leaps = false;
            Lift = 0;
            EndTrick();
            Kick(-7);
            Dust(4);
            nextWalk = Rand(1.5, 3);
            if (!leapsToWindow) return;
            foreach (Ledge ledge in ledges)
                if (ledge.Id == jumpId && Math.Abs(ledge.Y - Position.Y) < 40 * Scale)
                {
                    Perch = jumpId;
                    Position.Y = ledge.Y;
                    restTime = 0;
                    nextWalk = Rand(3, 6);
                    Mind.Think("Ngồi trên cửa sổ");
                    Talk(lines.Perched, "perched", 40);
                    Mind.HadFun(0.05);
                    return;
                }
        }

        /// The best of a few random places: not where the user works, not where it was carried away from.
        Vec Spot(Area area, double reach)
        {
            Vec best = Position;
            double bestScore = double.NegativeInfinity;
            for (int i = 0; i < 7; i++)
            {
                double y = Coin() ? area.MinY + Rand(0, Math.Min(70 * Density, area.Height)) : Rand(area.MinY, area.MaxY);
                Vec p = new Vec(Rand(area.MinX, area.MaxX), y);
                double d = new Vec(p.X - Position.X, p.Y - Position.Y).Length;
                if (d > reach) p = new Vec(Position.X + (p.X - Position.X) * reach / d, Position.Y + (p.Y - Position.Y) * reach / d);
                double score = Mind.Rate(p, ActiveCursor, 180 * SpeedScale) + Rand(0, 0.6);
                if (score > bestScore) { best = p; bestScore = score; }
            }
            return best;
        }

        /// The cursor, while the user is actually using it.
        Vec? ActiveCursor { get { return now - cursorMovedAt < 6 ? cursor : (Vec?)null; } }

        void SetGoal(Vec point, double speed, Gait next = Gait.Normal, Arrival then = Arrival.Nothing, bool wanders = false)
        {
            goal = point;
            goalGap = 0;
            topSpeed = speed;
            gait = next;
            onArrival = then;
            double d = new Vec(point.X - Position.X, point.Y - Position.Y).Length;
            bend = wanders ? Rand(-0.85, 0.85) : 0;
            pauseAt = wanders && speed < 300 * SpeedScale && d > 160 * Scale && Rng.Next(5) < 2 ? d * Rand(0.35, 0.6) : -1;
        }

        /// Spends some time on a quiet activity.
        void Pass(Trick next, string thought, double seconds)
        {
            Mind.Think(thought);
            TrickMirrored = Direction == 0 || Direction == 8 ? Coin() : Direction > 8;
            Start(next);
            trickLength = seconds;
        }

        void Arrive()
        {
            Arrival then = onArrival;
            onArrival = Arrival.Nothing;
            switch (then)
            {
                case Arrival.Sleep:
                    Pass(Trick.Yawn, "Sắp ngủ", 0);
                    sleepsNext = true;
                    break;
                case Arrival.Lounge: Pass(Trick.Lounge, "Nằm ở chỗ quen", Rand(9, 20)); break;
                case Arrival.Jump:
                    foreach (Ledge ledge in ledges)
                        if (ledge.Id == jumpId && ledge.To - ledge.From > 90 * Scale)
                        {
                            Hop(new Vec(Clamp(Position.X, ledge.From + 44 * Scale, ledge.To - 44 * Scale), ledge.Y), 46 * Scale, true);
                            return;
                        }
                    break;
            }
        }

        /// Halfway there something catches its eye.
        void LookAround()
        {
            if (goal == null) return;
            Vec to = goal.Value;
            Arrival then = onArrival;
            Halt();
            unfinishedGoal = to;
            unfinishedSpeed = topSpeed;
            unfinishedGait = gait;
            unfinishedThen = then;
            nextWalk = Rand(1, 2.4);
            restTime = 0;
            if (Coin())
                Fx.Emit(FxKind.Question, new Vec(Head.X + 14 * Scale, Head.Y + 16 * Scale), new Vec(0, 12 * Scale), life: 1.1, size: 22 * Scale);
        }

        void ThrowDirt()
        {
            Fx.Emit(FxKind.Dust, new Vec(Position.X - Side * 22 * Scale, Position.Y + 8 * Scale), new Vec(-Side * Rand(60, 150) * Scale, Rand(90, 170) * Scale),
                    gravity: 480 * Scale, life: 0.55, size: Rand(9, 16) * Scale);
        }

        void Halt()
        {
            IsMoving = false;
            goal = null;
            onArrival = Arrival.Nothing;
            pauseAt = -1;
            velocity = new Vec();
            windUp = 0;
            if (Trick == Trick.None) Play(Anim.Idle);
        }

        // ---- Scenes with the other pet

        /// Awake, free and not busy with the user.
        public bool CanPlay
        {
            get { return roams && !IsHeld && !IsCarrying && !InScene && Perch == null && (Trick == Trick.None || IsCalmTrick(Trick)) && Anim != Anim.Sleep && now >= typingUntil && pending == null; }
        }

        /// On the floor and awake enough to run after a ball.
        public bool CanFetch { get { return CanPlay && Mind.Energy > 0.12; } }

        public void EnterScene()
        {
            if (Trick != Trick.None) EndTrick();
            Halt();
            Perch = null;
            unfinishedGoal = null;
            InScene = true;
            restTime = 0;
        }

        public void LeaveScene()
        {
            if (!InScene) return;
            InScene = false;
            if (Trick == Trick.Act) EndTrick();
            Halt();
            nextWalk = Rand(2, 5);
        }

        /// Walks or runs to a point; call again to change it on the way.
        public void Go(Vec point, double speed, double gap = 0, bool crawls = false)
        {
            if (Trick == Trick.Act) { Trick = Trick.None; Play(Anim.Idle); }
            goal = point;
            goalGap = gap;
            topSpeed = speed;
            gait = crawls ? Gait.Crawl : Gait.Normal;
            bend = 0;
            pauseAt = -1;
            onArrival = Arrival.Nothing;
        }

        /// Plays an animation on the spot until told otherwise.
        public void Act(Anim next, bool facingRight, Vec point)
        {
            Position = point;
            if (IsMoving) Halt();
            TrickMirrored = !facingRight;
            if (AnimInfo.IsDirectional(next)) Direction = facingRight ? 2 : 14;
            if (Trick != Trick.Act) Start(Trick.Act);
            SwitchTo(next);
        }

        /// Knocks the pet away; it slides, bounces and ends up dizzy.
        public void Launch(Vec impulse)
        {
            InScene = false;
            Halt();
            TrickMirrored = impulse.X < 0;
            Start(Trick.Thrown);
            velocity = impulse;
            nextWalk = Rand(3, 6);
        }

        public void Jolt(double impulse) { Kick(impulse); }

        /// Slides, bounces off the screen edges and ends up dizzy.
        void Slide(double dt)
        {
            double drag = Math.Exp(-dt * 2.4);
            velocity.X *= drag;
            velocity.Y *= drag;
            Position.X += velocity.X * dt;
            Position.Y += velocity.Y * dt;
            Area? here = Playground;
            if (here != null)
            {
                Area home = here.Value;
                if ((Position.X < home.MinX && velocity.X < 0) || (Position.X > home.MaxX && velocity.X > 0)) { velocity.X *= -0.7; Bump(); }
                if ((Position.Y < home.MinY && velocity.Y < 0) || (Position.Y > home.MaxY && velocity.Y > 0)) { velocity.Y *= -0.7; Bump(); }
            }
            Trail(dt, 0.06);
            if (velocity.Length < 120 * Density || trickTime > 3)
            {
                velocity = new Vec();
                Kick(-5);
                Dust(5);
                Start(Trick.Dizzy);
                sulksNext = sulksAfterThrow;
                sulksAfterThrow = false;
            }
        }

        void Bump()
        {
            Kick(-6);
            Fx.Emit(FxKind.Bang, new Vec(Position.X, Position.Y + 36 * Scale), life: 0.35, size: 44 * Scale, grow: 1.2);
        }

        // ---- Reactions

        /// Shown together with the pet; null when it holds nothing.
        public Prop Prop
        {
            get
            {
                if (Mouthful != null || (IsCarrying && hasFile))
                {
                    // Follow the mouth of the walking sprite as it turns (projection of the 3D model).
                    double a = Direction * Math.PI / 8;
                    double bob = IsMoving ? Math.Sin(clock / AnimInfo.Frames(Anim) * 2 * Math.PI) * 2.5 : 0;
                    return new Prop { Kind = Mouthful ?? FxKind.File, Size = 34 * Scale, Angle = -Math.Sin(a) * 0.35 + bob * 0.04, Behind = Math.Cos(a) < -0.3,
                                      Position = new Vec(Position.X + Math.Sin(a) * 45 * Scale, Position.Y + Lift + (29 - 15 * Math.Cos(a) + bob) * Scale) };
                }
                if (now < typingUntil && !IsMoving && !IsHeld && Perch == null && (Trick == Trick.None || IsPawing))
                    return new Prop { Kind = FxKind.Keyboard, Size = 58 * Scale,
                                      Position = new Vec(Position.X + (Direction > 8 ? -8 : 8) * Scale, Position.Y - 9 * Scale) };
                return null;
            }
        }

        public void React(Happening e)
        {
            switch (e.Kind)
            {
                case HappeningKind.DragStarted:
                    if (IsHeld) return;
                    if (!e.Files) { Talk(lines.DragOther, "dragOther", 60); return; }
                    if (Trick != Trick.None) EndTrick();
                    Lift = 0;
                    leaps = false;
                    Perch = null;
                    unfinishedGoal = null;
                    restTime = 0;
                    InScene = false;
                    IsCarrying = true;
                    Mind.Think("Tha file giùm sếp");
                    hasFile = new Vec(cursor.X - Position.X, cursor.Y - Position.Y).Length < 150 * Scale;
                    goal = null;
                    nextWalk = Rand(5, 9);
                    Kick(5);
                    Talk(lines.Carry, "carry", 6);
                    break;
                case HappeningKind.DragEnded:
                    if (!e.Files || !IsCarrying) return;
                    Prop file = Prop;
                    if (file != null)
                        Fx.Emit(FxKind.File, file.Position, new Vec(0, 60 * Scale), gravity: 420 * Scale, life: 0.5, size: file.Size, grow: 0.6, spin: 5);
                    IsCarrying = false;
                    if (hasFile) { pending = e; pendingUntil = now + 4; }
                    else Talk(lines.TooLate, "tooLate", 8);
                    if (roams) Halt();
                    break;
                case HappeningKind.Keys: Type(e.Count); break;
                case HappeningKind.Copied:
                    Fx.Emit(FxKind.File, new Vec(Head.X + 26 * Scale, Head.Y), new Vec(-14 * Scale, 30 * Scale), life: 0.8, size: 22 * Scale, grow: 0.5);
                    Kick(3);
                    Talk(lines.Copied, "copied", 45);
                    break;
                default:
                    pending = e;
                    pendingUntil = now + 8;
                    break;
            }
        }

        /// Larger reactions wait until the pet has finished its trick.
        void HandlePending()
        {
            if (pending == null) return;
            if (now > pendingUntil) { pending = null; return; }
            if (InScene || Perch != null) return;
            if (roams && IsMoving && !IsCarrying) Halt();
            if (IsMoving || IsCarrying || IsHeld || !IsFree) return;
            Happening e = pending;
            pending = null;
            restTime = 0;
            switch (e.Kind)
            {
                case HappeningKind.DragEnded:
                    Perform(Trick.Love, true);
                    Talk(lines.Delivered, "delivered", 4);
                    break;
                case HappeningKind.BusyMachine:
                    Burst(FxKind.Drop, 6, 110, 14, 260);
                    Kick(-4);
                    Say(lines.Busy);
                    break;
                case HappeningKind.AppOpened: Opened(e.App, e.Name); break;
                case HappeningKind.AppClosed:
                    Perform(Coin() ? Trick.PawL : Trick.PawR, true);
                    Say(new[] { "Tạm biệt " + e.Name + "!", e.Name + " đi ngủ rồi.", "Bái bai " + e.Name + "." });
                    break;
                case HappeningKind.DiskAdded:
                    isSniffing = true;
                    Perform(Trick.Eat, true);
                    OnSay("Ổ " + e.Name + " hả? Để em ngửi thử.");
                    break;
                case HappeningKind.DiskRemoved: Perform(Trick.Sneeze, true); break;
                case HappeningKind.PluggedIn:
                    Burst(FxKind.Bolt, 6, 130, 20, 60);
                    Perform(Trick.Zoomies, true);
                    Say(lines.Plugged);
                    break;
                case HappeningKind.Unplugged:
                    Kick(-5);
                    Say(lines.Unplugged);
                    break;
                case HappeningKind.BatteryLow:
                    Perform(Trick.PlayDead, true);
                    Say(lines.BatteryLow);
                    break;
                case HappeningKind.WokeUp:
                    Perform(Trick.Dance, true);
                    Say(lines.WokeUp);
                    break;
            }
        }

        void Opened(AppKind kind, string name)
        {
            switch (kind)
            {
                case AppKind.Music: Perform(Trick.Dance, true); Say(lines.OpenMusic); break;
                case AppKind.Game: Perform(Trick.Zoomies, true); Say(lines.OpenGame); break;
                case AppKind.Code: Perform(Trick.Howl, true); Say(lines.OpenCode); break;
                case AppKind.Chat: Perform(Trick.Twerk, true); Say(lines.OpenChat); break;
                case AppKind.Browser: Perform(Trick.Moonwalk, true); Say(lines.OpenBrowser); break;
                case AppKind.Office: Perform(Trick.Roll, true); Say(lines.OpenOffice); break;
                case AppKind.Art:
                    Burst(FxKind.Sparkle, 7, 120, 18, 60);
                    Kick(5);
                    Say(lines.OpenArt);
                    break;
                default:
                    Burst(FxKind.Star, 4, 100, 16, 60);
                    Kick(5);
                    Say(new[] { "Mở " + name + " hả sếp?", name + " kìa!", "Ồ, " + name + "." });
                    break;
            }
        }

        /// Drums on a little keyboard, one paw per key press.
        void Type(int count)
        {
            if (count <= 0 || InScene || Perch != null) return;
            if (now >= typingUntil) { typingSince = now; keyCount = 0; }
            keyCount += count;
            typingUntil = now + 1.4;
            restTime = 0;
            if (roams && IsMoving && !IsCarrying) Halt();
            if (IsMoving || IsCarrying || IsHeld || !IsFree || Trick == Trick.Beg) return;
            Mind.Think("Gõ phím phụ sếp");
            if (Direction > 3 && Direction < 13) Direction = Direction <= 8 ? 1 : 15;
            Start(leftPawNext ? Trick.PawL : Trick.PawR);
            clock = 3; // skip the wind-up, land the paw at once
            Frame = 3;
            leftPawNext = !leftPawNext;
            Kick(-0.8);
            double seconds = now - typingSince;
            if (seconds > 4 && keyCount / seconds > 6) Talk(lines.TypeFast, "typeFast", 60);
            else if (keyCount > 250) Talk(lines.TypeLong, "typeLong", 300);
        }

        /// Says something unless the same topic came up moments ago.
        void Talk(string[] what, string topic, double interval)
        {
            double last;
            if (lastSaid.TryGetValue(topic, out last) && now - last < interval) return;
            lastSaid[topic] = now;
            Say(what);
        }

        void Start(Trick next)
        {
            Fx.Remove(FxKind.Bone);
            Fx.Remove(FxKind.Disk);
            if (next != Trick.Eat) isSniffing = false;
            Trick = next;
            trickTime = 0;
            trickPhase = 0;
            fxClock = 0;
            trickOrigin = Position;
            trickCursor = cursor;
            switch (next)
            {
                case Trick.Zoomies:
                case Trick.TailChase: Play(Anim.Run); break;
                case Trick.Moonwalk:
                    Play(Anim.Walk);
                    Direction = TrickMirrored ? 12 : 4;
                    break;
                case Trick.Fart:
                    Play(Anim.Shock);
                    for (int i = 0; i < 4; i++)
                        Fx.Emit(FxKind.Stink, new Vec(Position.X - Side * 26 * Scale, Position.Y + 24 * Scale),
                                new Vec(-Side * (24 + i * 16) * Scale, (10 + i * 13) * Scale), life: 1.1 + i * 0.2, size: (18 + i * 4) * Scale, grow: 1.5, sway: 3);
                    Kick(5);
                    break;
                case Trick.Poke:
                    Play(Anim.Shock);
                    Burst(FxKind.Drop, 5, 130, 14, 320);
                    Kick(-5);
                    break;
                case Trick.PlayDead:
                    Play(Anim.Dead);
                    Fx.Emit(FxKind.Bang, new Vec(Position.X + Side * 30 * Scale, Position.Y + 58 * Scale), life: 0.45, size: 46 * Scale, grow: 1.2);
                    break;
                case Trick.Eat:
                    Play(Anim.Eat);
                    Fx.Emit(isSniffing ? FxKind.Disk : FxKind.Bone, new Vec(Position.X + Side * 36 * Scale, Position.Y + 4 * Scale), life: 3.1, size: 34 * Scale, grow: 0.25);
                    break;
                case Trick.Tumble:
                    Play(Anim.Tumble);
                    Dust(4);
                    break;
                case Trick.Thrown: Play(Anim.Tumble); break;
                case Trick.Leap: Play(Anim.Run); break;
                case Trick.Fall: Play(Anim.Held); break;
                case Trick.Stretch: Play(Anim.Stretch); break;
                case Trick.Yawn: Play(Anim.Yawn); break;
                case Trick.Groom: Play(Anim.Groom); break;
                case Trick.Lounge: Play(Anim.Lounge); break;
                case Trick.Dig: Play(Anim.Dig); break;
                case Trick.Beg: Play(Anim.Beg); break;
                case Trick.Sulk:
                    Play(Anim.Idle);
                    Direction = 8;
                    break;
                case Trick.Balloon: Play(Anim.Balloon); break;
                case Trick.Twerk: Play(Anim.Twerk); break;
                case Trick.Dance: Play(Anim.Dance); break;
                case Trick.Howl: Play(Anim.Howl); break;
                case Trick.Scoot: Play(Anim.Scoot); break;
                case Trick.Sneeze: Play(Anim.Sneeze); break;
                case Trick.Roll: Play(Anim.Roll); break;
                case Trick.Love: Play(Anim.Love); break;
                case Trick.Dizzy: Play(Anim.Dizzy); break;
                case Trick.PawL: Play(Anim.PawL); break;
                case Trick.PawR: Play(Anim.PawR); break;
            }
        }

        void EndTrick()
        {
            Fx.Remove(FxKind.Bone);
            Fx.Remove(FxKind.Disk);
            isSniffing = false;
            Trick = Trick.None;
            velocity = new Vec();
            Play(restTime > 3.5 ? Anim.Sit : Anim.Idle);
        }

        // ---- Tick

        public void Tick(double rawDt, Vec next)
        {
            double dt = Clamp(rawDt, 0, 0.1);
            now += dt;
            Mind.Tick(dt, Anim == Anim.Sleep ? Doing.Sleeping : InScene ? Doing.Playing : Anim == Anim.Run ? Doing.Running : IsMoving ? Doing.Walking : Doing.Resting);
            Vec before = cursor;
            Watch(next);
            if (IsHeld)
            {
                Hang(dt, before);
                AdvanceFrame(dt);
                Settle(dt);
                Fx.Tick(dt);
                return;
            }
            double dx = cursor.X - Position.X, dy = cursor.Y - (Position.Y + 30 * Scale);
            double distance = new Vec(dx, dy).Length;

            HandlePending();

            if (IsCarrying && !hasFile && distance < 150 * Scale)
            {
                hasFile = true;
                Burst(FxKind.Sparkle, 3, 80, 13, 60);
                Kick(4);
            }
            if (!Follows)
            {
                if (goal != null && !IsMoving && (Trick == Trick.None || (InScene && Trick == Trick.Act)))
                {
                    IsMoving = true;
                    peakSpeed = 0;
                    windUp = topSpeed > 300 * Density && new Vec(goal.Value.X - Position.X, goal.Value.Y - Position.Y).Length > 480 * Scale ? 0.24 : 0;
                }
            }
            else if (!IsMoving && distance > StartRadius && MayLeave(distance))
            {
                if (Anim == Anim.Sleep && Coin()) Say(lines.Wake);
                if (Trick != Trick.None) EndTrick();
                IsMoving = true;
                peakSpeed = 0;
                windUp = distance > 480 * Scale ? 0.24 : 0;
            }
            if (IsMoving)
            {
                if (Follows) Move(dt, dx, dy, distance, StopRadius, 2000 * Density);
                else if (goal != null)
                {
                    double gx = goal.Value.X - Position.X, gy = goal.Value.Y - Position.Y;
                    double d = new Vec(gx, gy).Length;
                    // Swing out to one side and straighten up on the way, but never off the screen.
                    Area? home = Playground;
                    if (home != null && home.Value.Gap(Position) > 0) bend = 0;
                    double a = bend * Math.Min(1, d / (380 * Scale)), cos = Math.Cos(a), sin = Math.Sin(a);
                    Move(dt, gx * cos - gy * sin, gx * sin + gy * cos, d, goalGap, topSpeed);
                    if (pauseAt > 0 && IsMoving && d < pauseAt) LookAround();
                }
                else Halt();
            }
            else if (Trick != Trick.None) Update(Trick, dt);
            else Rest(dt);
            AdvanceFrame(dt);
            Settle(dt);
            Fx.Tick(dt);
        }

        /// A trick is only abandoned when the cursor really goes somewhere else.
        bool MayLeave(double distance)
        {
            if (Trick == Trick.None) return true;
            if (Trick == Trick.PawL || Trick == Trick.PawR || Trick == Trick.Love) return distance > StartRadius * 1.3;
            return distance > StartRadius * 2.5 && new Vec(cursor.X - trickCursor.X, cursor.Y - trickCursor.Y).Length > StartRadius * 2.5;
        }

        /// Rubbing the cursor back and forth over the corgi counts as petting.
        void Watch(Vec next)
        {
            double dx = next.X - cursor.X;
            if (Math.Abs(dx) + Math.Abs(next.Y - cursor.Y) > 0.5) cursorMovedAt = now;
            cursor = next;
            strokes.RemoveAll(t => now - t > 1.4);
            if (IsMoving || Math.Abs(next.X - Position.X) >= 62 * Scale || Math.Abs(next.Y - Position.Y - 40 * Scale) >= 56 * Scale)
            {
                strokeLength = 0;
                return;
            }
            if (dx * strokeDirection < 0)
            {
                if (strokeLength > 9 * Scale) strokes.Add(now);
                strokeLength = 0;
            }
            if (dx != 0) strokeDirection = dx;
            strokeLength += Math.Abs(dx);
            if (strokes.Count >= 3 && (Trick == Trick.None || IsCalmTrick(Trick) || Trick == Trick.Sulk) && !IsCarrying && !InScene)
            {
                restTime = 0;
                TrickMirrored = Direction > 8;
                Say(Trick == Trick.Sulk ? lines.Forgive : lines.Love);
                Mind.WasPetted();
                Mind.Think("Được vuốt ve, sướng ghê");
                Start(Trick.Love);
            }
        }

        void Move(double dt, double dx, double dy, double distance, double stop, double top)
        {
            restTime = 0;
            int target = DirectionOf(dx, dy);
            if (windUp > 0)
            {
                // Cartoon start: legs spin on the spot before the corgi takes off.
                windUp -= dt;
                SwitchTo(Anim.Run);
                velocity = new Vec();
                Turn(target, dt, 0.012);
                Trail(dt, 0.05);
                if (windUp <= 0) Kick(-4);
                return;
            }
            double gap = distance - stop;
            if (gap <= 1)
            {
                bool wasSprinting = peakSpeed > (Follows ? 900 : 600) * Density;
                IsMoving = false;
                goal = null;
                velocity = new Vec();
                if (wasSprinting) Dust(6);
                Kick(wasSprinting ? -5 : -2);
                Play(Anim.Idle);
                if (wasSprinting && !IsCarrying && !InScene && onArrival == Arrival.Nothing && Rng.Next(3) == 0)
                {
                    TrickMirrored = Direction > 8;
                    Start(Trick.Tumble);
                    Say(lines.Tumble);
                }
                else if (!InScene && Trick == Trick.None) Arrive();
                return;
            }
            double speed = Math.Min(Math.Max(gap * 5, 70 * Density), top);
            double blend = 1 - Math.Exp(-dt * 12);
            velocity.X += (dx / distance * speed - velocity.X) * blend;
            velocity.Y += (dy / distance * speed - velocity.Y) * blend;
            // Never step past the stop radius, whatever the frame time was.
            double step = velocity.Length * dt;
            double clamp = step > gap ? gap / step : 1;
            Position.X += velocity.X * dt * clamp;
            Position.Y += velocity.Y * dt * clamp;

            double current = velocity.Length;
            peakSpeed = Math.Max(peakSpeed, current);
            // Hysteresis so the gait does not flicker around the threshold.
            bool running = Anim == Anim.Run ? current > 190 * Density : current > 270 * Density;
            SwitchTo(gait == Gait.Crawl && !Follows ? Anim.Crawl : running ? Anim.Run : Anim.Walk);
            Turn(target, dt, 0.022);
            if (current > 520 * Density) Trail(dt, 0.07);
        }

        void Rest(double dt)
        {
            restTime = IsCarrying || InScene ? 0 : restTime + dt;
            if (restTime > 45 && roams && now > napUntil)
            {
                // Only a nap: get up again and walk on.
                restTime = 0;
                nextWalk = 1;
                Say(lines.Nap);
                Pass(Trick.Stretch, "Vươn vai", 0);
                return;
            }
            if (restTime > 45)
            {
                if (Anim != Anim.Sleep)
                {
                    nextSnore = 1;
                    Play(Anim.Sleep);
                    if (Perch == null) Mind.Think("Đang ngủ");
                }
                // Sleeps until rested, unless told to stay in bed.
                if (!double.IsPositiveInfinity(napUntil) && Mind.Energy < 0.8) napUntil = Math.Max(napUntil, now + 1);
                nextSnore -= dt;
                if (nextSnore <= 0)
                {
                    Fx.Emit(FxKind.Zzz, new Vec(Head.X + 24 * Scale, Head.Y - 14 * Scale), new Vec(10 * Scale, 24 * Scale),
                            life: 2, size: 18 * Scale, grow: 1.5, sway: 5 * Scale);
                    nextSnore = 1.5;
                }
                return;
            }
            SwitchTo(restTime > 3.5 ? Anim.Sit : Anim.Idle);
            // Keep an eye on the cursor, but never turn the back to the viewer.
            int target = DirectionOf(cursor.X - Position.X, cursor.Y - Position.Y - 30 * Scale);
            if (target > 3 && target <= 8) target = 3;
            else if (target > 8 && target < 13) target = 13;
            if (now - cursorMovedAt > 2.5) target = Direction <= 8 ? 1 : 15;
            Turn(target, dt, 0.06);

            if (IsCarrying || InScene || now < typingUntil) return;
            if (roams) { Decide(dt); return; }
            if (!AutoTricks) return;
            nextTrick -= dt;
            if (nextTrick > 0) return;
            nextTrick = Rand(11, 24);
            if (Rng.Next(4) == 0)
            {
                Say(lines.Idle);
                Kick(2);
                return;
            }
            double rested = restTime;
            Trick next;
            do next = Tricks.Menu[Rng.Next(Tricks.Menu.Length)].Trick;
            while (next == Trick.Sleep || next == lastAuto);
            lastAuto = next;
            Perform(next);
            restTime = rested;
        }

        // ---- Tricks

        void Update(Trick trick, double dt)
        {
            trickTime += dt;
            double t = trickTime;
            switch (trick)
            {
                case Trick.Zoomies:
                {
                    // Two laps of a figure of eight.
                    const double length = 3.2;
                    double phase = Math.Min(t / length, 1) * 4 * Math.PI;
                    Vec next = new Vec(trickOrigin.X + Side * Math.Sin(phase) * 190 * Scale, trickOrigin.Y + Math.Sin(phase * 2) * 62 * Scale);
                    if (dt > 0) velocity = new Vec((next.X - Position.X) / dt, (next.Y - Position.Y) / dt);
                    if (velocity.Length > 1) Direction = DirectionOf(velocity.X, velocity.Y);
                    Position = next;
                    Trail(dt, 0.05);
                    if (t >= length)
                    {
                        velocity = new Vec();
                        TrickMirrored = Direction > 8;
                        Start(Trick.Tumble);
                        Say(lines.ZoomiesEnd);
                    }
                    break;
                }
                case Trick.TailChase:
                {
                    double p = Math.Min(t / 2.6, 1);
                    double turns = 6 * p * p * (1.6 - 0.6 * p), a = turns * 2 * Math.PI;
                    Direction = (int)(turns * 16) % 16;
                    velocity = new Vec(700 * Scale, 0);
                    Position = new Vec(trickOrigin.X + (Math.Cos(a) - 1) * 10 * Scale, trickOrigin.Y + Math.Sin(a) * 5 * Scale);
                    Trail(dt, 0.12);
                    if (p >= 1)
                    {
                        Position = trickOrigin;
                        Start(Trick.Dizzy);
                        Say(lines.Dizzy);
                    }
                    break;
                }
                case Trick.Moonwalk:
                    velocity = new Vec(190 * Scale, 0);
                    Position.X -= Side * 58 * Scale * dt;
                    if (Every(0.3, dt)) FloatUp(FxKind.Note, Rand(-34, 34), 20);
                    if (t > 3.2)
                    {
                        Burst(FxKind.Sparkle, 7, 120, 18, 60);
                        Kick(4);
                        EndTrick();
                    }
                    break;
                case Trick.Balloon: UpdateBalloon(t, dt); break;
                case Trick.Thrown: Slide(dt); break;
                case Trick.Act: break;
                case Trick.Leap: FlyOn(); break;
                case Trick.Fall: KeepFalling(dt); break;
                case Trick.Yawn:
                    if (clock < AnimInfo.Frames(Anim)) break;
                    EndTrick();
                    if (sleepsNext)
                    {
                        sleepsNext = false;
                        restTime = 46;
                        napUntil = now + Rand(20, 40);
                    }
                    break;
                case Trick.Groom:
                case Trick.Lounge:
                case Trick.Beg:
                    if (t >= trickLength) EndTrick();
                    break;
                case Trick.Dig:
                    if (Mind.Species == Species.Corgi && Every(0.14, dt)) ThrowDirt();
                    if (t < trickLength) break;
                    EndTrick();
                    if (findsSnack)
                    {
                        findsSnack = false;
                        Start(Trick.Eat);
                        Say(lines.Snack);
                        Mind.Think(SnackThought);
                    }
                    break;
                case Trick.Sulk:
                    if (Every(2.2, dt)) Fx.Emit(FxKind.Stink, new Vec(Head.X, Head.Y + 14 * Scale), new Vec(0, 16 * Scale), life: 1, size: 15 * Scale, grow: 1.4);
                    if (t > 20) EndTrick();
                    break;
                case Trick.PlayDead:
                    if (trickPhase == 0 && t > 0.9)
                    {
                        trickPhase = 1;
                        Fx.Emit(FxKind.Ghost, new Vec(Head.X, Head.Y - 24 * Scale), new Vec(0, 26 * Scale), life: 2.4, size: 38 * Scale, grow: 1.1, sway: 9 * Scale);
                    }
                    if (t > 4.4)
                    {
                        Say(lines.Alive);
                        Kick(5);
                        EndTrick();
                    }
                    break;
                case Trick.Scoot:
                    Position.X += Side * Math.Max(0, Math.Sin(clock / 12 * 2 * Math.PI)) * 80 * Scale * dt;
                    Trail(dt, 0.16);
                    Finish(4);
                    break;
                case Trick.Sneeze:
                    if (trickPhase == 0 && Frame >= 8)
                    {
                        trickPhase = 1;
                        Say(lines.Sneeze);
                        Kick(-6);
                        for (int i = 0; i < 8; i++)
                            Fx.Emit(FxKind.Drop, new Vec(Position.X + Side * 36 * Scale, Position.Y + 34 * Scale),
                                    new Vec(Side * Rand(90, 230) * Scale, (i * 16 - 30) * Scale), gravity: 260 * Scale, life: 0.7, size: Rand(8, 15) * Scale, grow: 0.6);
                    }
                    if (Frame >= 8 && Frame < 11) Position.X -= Side * 70 * Scale * dt;
                    Finish(1);
                    break;
                case Trick.Love:
                    if (Every(0.22, dt)) FloatUp(FxKind.Heart, Rand(-30, 30), Rand(14, 24));
                    if (strokes.Count == 0 || now - strokes[strokes.Count - 1] >= 0.8) Finish(1);
                    break;
                case Trick.Dizzy:
                    if (Every(0.16, dt))
                    {
                        double a = trickTime * 7;
                        Fx.Emit((int)(trickTime * 6) % 3 == 0 ? FxKind.Swirl : FxKind.Star,
                                new Vec(Head.X + Math.Cos(a) * 32 * Scale, Head.Y + (18 + Math.Sin(a) * 8) * Scale), life: 0.55, size: 16 * Scale, grow: 0.7, spin: 4);
                    }
                    Finish(2);
                    if (Trick == Trick.None && sulksNext)
                    {
                        sulksNext = false;
                        Start(Trick.Sulk);
                        Say(lines.Sulk);
                        Mind.Think("Đang dỗi, cần vuốt ve");
                    }
                    break;
                case Trick.Howl:
                    if (Every(0.28, dt)) FloatUp(FxKind.Note, Side * Rand(10, 44), Rand(16, 24));
                    Finish(2);
                    break;
                case Trick.Dance:
                    if (Every(0.34, dt)) FloatUp(Coin() ? FxKind.Note : FxKind.Sparkle, Rand(-48, 48), 19);
                    Finish(5);
                    break;
                case Trick.Eat:
                    if (Every(0.3, dt))
                        Fx.Emit(FxKind.Dust, new Vec(Position.X + Side * 34 * Scale, Position.Y + 8 * Scale), new Vec(Rand(-50, 50) * Scale, 70 * Scale),
                                gravity: 260 * Scale, life: 0.5, size: 8 * Scale);
                    if (clock >= AnimInfo.Frames(Anim) * 3)
                    {
                        Burst(FxKind.Heart, 5, 80, 18, 60);
                        Say(isSniffing ? lines.Sniffed : lines.Fed);
                        if (!isSniffing)
                        {
                            if (Mind.Thought == SnackThought) Mind.Nibbled();
                            else Mind.Ate();
                        }
                        Kick(4);
                        EndTrick();
                    }
                    break;
                case Trick.Twerk: Finish(4); break;
                default: Finish(1); break;
            }
        }

        const string SnackThought = "Ăn đồ tự kiếm";

        /// Puffs up, drifts off the ground, bursts and whizzes back down.
        void UpdateBalloon(double t, double dt)
        {
            const double floatAt = 0.9, pop = 3.6, land = 4.6;
            if (t < floatAt) return;
            if (t < pop)
            {
                double p = (t - floatAt) / (pop - floatAt);
                Lift = Math.Max(0, 96 * Scale * p * p * (3 - 2 * p) + 3 * Scale * Math.Sin(t * 4) * p);
                popLift = Lift;
                fallSpeed = 0;
                return;
            }
            if (trickPhase == 0)
            {
                trickPhase = 1;
                Fx.Emit(FxKind.Bang, new Vec(Position.X, Position.Y + Lift + 40 * Scale), life: 0.4, size: 74 * Scale, grow: 1.3);
                Say(lines.Pop);
            }
            if (t < land)
            {
                double p = (t - pop) / (land - pop);
                Lift = popLift * (1 - p * p) + 34 * Scale * Math.Abs(Math.Sin(p * 3 * Math.PI)) * (1 - p);
                Position.X += Side * Math.Cos(p * 3 * Math.PI) * 330 * Scale * dt;
                if (Every(0.06, dt))
                    Fx.Emit(FxKind.Stink, new Vec(Position.X, Position.Y + Lift + 26 * Scale), life: 0.6, size: 18 * Scale, grow: 1.5, spin: 2);
                return;
            }
            Lift = 0;
            Dust(6);
            Kick(-7);
            Start(Trick.Dizzy);
        }

        void Finish(int loops)
        {
            if (clock >= AnimInfo.Frames(Anim) * loops) EndTrick();
        }

        // ---- Animation

        void AdvanceFrame(double dt)
        {
            double rate = AnimInfo.Fps(Anim);
            if (Anim == Anim.Walk || Anim == Anim.Run)
            {
                double speed = velocity.Length / Scale;
                rate *= Anim == Anim.Walk ? Clamp(speed / 150, 0.6, 1.5) : Clamp(speed / 600, 0.8, 1.5);
            }
            clock += dt * rate;
            double t = trickTime;
            if (Trick == Trick.Balloon) // 0-7 inflate, 8-15 float (loop), 16-23 deflate spin (loop)
                Frame = t < 0.9 ? Math.Min((int)(t / 0.9 * 8), 7) : t < 3.6 ? 8 + (int)((t - 0.9) * 8) % 8 : 16 + Math.Min((int)((t - 3.6) * 16), 15) % 8;
            else if (Trick == Trick.Leap) Frame = 0; // stretched out in the middle of a gallop
            else if (Trick == Trick.PlayDead) // 0-7 drop, hold (one leg twitches), 17-19 peek
                Frame = t < 0.65 ? Math.Min((int)(t * 12), 7) : t < 3.3 ? 8 + (int)((t - 0.65) * 4) % 8 : Math.Min(17 + (int)((t - 3.3) * 3), 19);
            else
                Frame = (int)clock % AnimInfo.Frames(Anim);
        }

        /// Springs for squash and lean, and gravity for a corgi that was interrupted in the air.
        void Settle(double dt)
        {
            for (double left = dt; left > 0;)
            {
                double h = Math.Min(left, 1.0 / 120);
                left -= h;
                squashVelocity += (-420 * (Squash - 1) - 17 * squashVelocity) * h;
                Squash += squashVelocity * h;
                if (IsHeld)
                {
                    // Loose pendulum: the feet trail behind the hand.
                    double target = -Clamp(handVelocity.X / (1600 * Density), -1, 1) * 0.75;
                    leanVelocity += (110 * (target - Lean) - 5 * leanVelocity) * h;
                }
                else
                {
                    double target = IsMoving ? -Clamp(velocity.X / (2000 * Density), -1, 1) * 0.17 : 0;
                    leanVelocity += (260 * (target - Lean) - 20 * leanVelocity) * h;
                }
                Lean += leanVelocity * h;
            }
            Squash = Clamp(Squash, 0.72, 1.28);
            if (Lift > 0 && Trick != Trick.Balloon && Trick != Trick.Leap)
            {
                fallSpeed += 1600 * Scale * dt;
                Lift = Math.Max(0, Lift - fallSpeed * dt);
                if (Lift == 0) { Kick(-6); Dust(4); fallSpeed = 0; }
            }
        }

        void Kick(double impulse) { squashVelocity += impulse; }
        void Play(Anim next) { Anim = next; clock = 0; Frame = 0; }
        void SwitchTo(Anim next) { if (Anim != next) Play(next); }

        void Turn(int target, double dt, double stepTime)
        {
            turnClock += dt;
            if (turnClock < stepTime) return;
            int steps = (int)(turnClock / stepTime);
            turnClock -= steps * stepTime;
            for (int i = 0; i < steps && Direction != target; i++)
            {
                int clockwise = (target - Direction + 16) % 16;
                Direction = (Direction + (clockwise <= 8 ? 1 : 15)) % 16;
            }
        }

        static int DirectionOf(double dx, double dy)
        {
            int sector = (int)Math.Round(Math.Atan2(dx, -dy) / (Math.PI / 8), MidpointRounding.AwayFromZero);
            return (sector + 16) % 16;
        }

        // ---- Effects

        void Say(string[] what) { OnSay(what[Rng.Next(what.Length)]); }

        bool Every(double interval, double dt)
        {
            fxClock += dt;
            if (fxClock < interval) return false;
            fxClock = 0;
            return true;
        }

        void FloatUp(FxKind kind, double x, double size)
        {
            Fx.Emit(kind, new Vec(Head.X + x * Scale, Head.Y), new Vec(x * 0.4 * Scale, 44 * Scale),
                    life: 1.3, size: size * Scale, angle: Rand(-0.25, 0.25), sway: 5 * Scale);
        }

        void Burst(FxKind kind, int count, double speed, double size, double gravity)
        {
            for (int i = 0; i < count; i++)
            {
                double a = Math.PI * (0.1 + 0.8 * (i + 0.5) / count);
                Fx.Emit(kind, new Vec(Head.X, Head.Y - 12 * Scale), new Vec(Math.Cos(a) * speed * Scale, Math.Sin(a) * speed * Scale),
                        gravity: gravity * Scale, life: 0.9, size: size * Scale, grow: 0.7, spin: Rand(-3, 3));
            }
        }

        void Dust(int count)
        {
            for (int i = 0; i < count; i++)
            {
                double s = i % 2 == 0 ? 1 : -1;
                Fx.Emit(FxKind.Dust, new Vec(Position.X + s * 16 * Scale, Position.Y + 2 * Scale),
                        new Vec(s * Rand(30, 100) * Scale, Rand(8, 40) * Scale), life: Rand(0.35, 0.6), size: Rand(14, 24) * Scale, grow: 1.5);
            }
        }

        void Trail(double dt, double interval)
        {
            dustClock += dt;
            if (dustClock < interval) return;
            dustClock = 0;
            double back = Direction * Math.PI / 8;
            Fx.Emit(FxKind.Dust, new Vec(Position.X - Math.Sin(back) * 28 * Scale, Position.Y + (4 + Math.Cos(back) * 10) * Scale),
                    new Vec(-Math.Sin(back) * 36 * Scale, 22 * Scale), life: 0.45, size: Rand(12, 20) * Scale, grow: 1.7);
        }
    }
}
