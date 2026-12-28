using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace CorgiCursor
{
    /// Runs the pets on their own thread: input, behaviour and drawing, once per frame of the compositor.
    sealed class Overlay
    {
        /// Settings and commands from other threads; run on the overlay thread.
        readonly ConcurrentQueue<Action> commands = new ConcurrentQueue<Action>();
        readonly Thread thread;
        readonly Action<Species> onMenu;
        volatile bool quit;

        // Overlay thread only
        readonly List<Pet> pets = new List<Pet>();
        readonly Random random = new Random();
        Duo duo;
        Playtime playtime;
        BallWindow ballWindow;
        Watcher watcher;
        readonly Settings settings;
        double ledgesAt, saveAt;
        volatile PetStatus corgiStatus = new PetStatus(), catStatus = new PetStatus();
        double scale;
        bool talk, tricks, react, follow, wantsCat;
        bool visible = true, mouseLeft, mouseRight, corgiInFront;
        bool? drag;                 // files? while something is being dragged
        int clipboard, keysSeen;
        double now, slowCheckAt, orderAt;

        Pet Corgi { get { return pets[0]; } }
        Pet Cat { get { return pets.Count > 1 ? pets[1] : null; } }

        /// onMenu is called on the overlay thread when a pet is right-clicked.
        public Overlay(Settings settings, Action<Species> onMenu)
        {
            this.onMenu = onMenu;
            this.settings = settings;
            scale = settings.Scale;
            talk = settings.Talk;
            tricks = settings.AutoTricks;
            react = settings.React;
            follow = settings.Follow;
            wantsCat = settings.Cat;
            thread = new Thread(Run) { IsBackground = true, Name = "Pets" };
            thread.SetApartmentState(ApartmentState.STA);
            thread.Start();
        }

        public void Perform(Species species, Trick trick) { commands.Enqueue(() => (species == Species.Cat && Cat != null ? Cat : Corgi).Brain.Perform(trick)); }
        public void Play(Game game)
        {
            commands.Enqueue(() =>
            {
                if (playtime != null) playtime.Stop();
                if (duo != null) duo.Play(game);
            });
        }
        public void ThrowBall() { commands.Enqueue(Throw); }
        public void PutBallAway() { commands.Enqueue(RemoveBall); }

        /// Latest needs and thought, for the control panel; safe to read from any thread.
        public PetStatus StatusOf(Species species) { return species == Species.Cat ? catStatus : corgiStatus; }
        public void SetScale(double value) { commands.Enqueue(() => { scale = value; ApplySettings(); }); }
        public void SetTalk(bool on) { commands.Enqueue(() => talk = on); }
        public void SetAutoTricks(bool on) { commands.Enqueue(() => { tricks = on; ApplySettings(); }); }
        public void SetReact(bool on) { commands.Enqueue(() => { react = on; EndDrag(); }); }
        public void SetFollow(bool on) { commands.Enqueue(() => { follow = on; ApplySettings(); }); }
        public void SetCat(bool on) { commands.Enqueue(() => { wantsCat = on; UpdateCat(); }); }
        public void SetVisible(bool on) { commands.Enqueue(() => { visible = on; foreach (Pet pet in pets) pet.Show(on); if (ballWindow != null) ballWindow.Show(on); }); }

        public void Stop()
        {
            quit = true;
            thread.Join(1500);
        }

        void Run()
        {
            try { Loop(); }
            catch (Exception error) { Program.Fail(error); }
        }

        void Loop()
        {
            Native.POINT mouse;
            Native.GetCursorPos(out mouse);
            pets.Add(NewPet(Species.Corgi, new Vec(mouse.X + 160, -mouse.Y - 60)));
            UpdateAreas();
            ApplySettings();
            UpdateCat();
            Corgi.Show(true);
            Corgi.Brain.Greet(DateTime.Now.Hour);
            clipboard = Native.GetClipboardSequenceNumber();
            Corgi.Window.CountKeys();
            watcher = new Watcher(e => commands.Enqueue(() => React(e)));

            Stopwatch watch = Stopwatch.StartNew();
            while (!quit)
            {
                Application.DoEvents();
                Action command;
                while (commands.TryDequeue(out command)) command();

                double before = now;
                now = watch.Elapsed.TotalSeconds;
                if (!visible) { Thread.Sleep(60); continue; }
                Tick(now - before);

                bool ballRolls = playtime != null && (playtime.IsPlaying || (playtime.Ball.IsMoving && !playtime.Ball.InMouth));
                if (!ballRolls && !pets.Any(pet => pet.IsLively)) Thread.Sleep(40);
                else if (Native.DwmFlush() != 0) Thread.Sleep(12); // no compositor, e.g. some remote sessions
            }
            watcher.Stop();
            Save();
            RemoveBall();
            foreach (Pet pet in pets) pet.Dispose();
        }

        Pet NewPet(Species species, Vec position)
        {
            Pet pet = new Pet(species, position);
            pet.Brain.OnSay = line => { if (talk) pet.Bubble.Show(line, pet.Window.Graphics); };
            pet.Brain.OnHush = () => pet.Bubble.Hide();
            pet.Window.OnPickUp = () => pet.Brain.PickUp();
            pet.Window.OnLetGo = () => pet.Brain.LetGo();
            pet.Window.OnPoke = () => pet.Brain.Touch();
            pet.Window.OnMenu = () => onMenu(species);
            settings.Recall(species, pet.Brain.Mind);
            return pet;
        }

        void UpdateCat()
        {
            if (wantsCat == (Cat != null)) return;
            if (wantsCat)
            {
                // Strolls in from the far edge of the screen.
                Area area = Corgi.Brain.Playground ?? new Area(0, -600, 800, 0);
                double x = Corgi.Brain.Position.X > (area.MinX + area.MaxX) / 2 ? area.MinX : area.MaxX;
                Pet cat = NewPet(Species.Cat, new Vec(x, area.MinY + 30));
                pets.Add(cat);
                duo = new Duo(Corgi.Brain, cat.Brain) { Bond = settings.Bond };
                RestartPlaytime();
                UpdateAreas();
                ApplySettings();
                if (visible) cat.Show(true);
                cat.Brain.Greet(15);
            }
            else
            {
                Pet cat = Cat;
                Save();
                if (playtime != null) playtime.Stop();
                pets.Remove(cat);
                cat.Dispose();
                duo = null;
                Corgi.Brain.LeaveScene();
                RestartPlaytime();
            }
            orderAt = 0;
        }

        void ApplySettings()
        {
            Corgi.Brain.Roams = !follow;
            foreach (Pet pet in pets)
            {
                pet.Brain.AutoTricks = tricks;
                pet.Resize(scale);
            }
        }

        void UpdateAreas()
        {
            List<Area> areas = Screen.AllScreens.Select(s => new Area(s.WorkingArea.Left, -s.WorkingArea.Bottom, s.WorkingArea.Right, -s.WorkingArea.Top)).ToList();
            foreach (Pet pet in pets) pet.Brain.Areas = areas;
            if (playtime != null) playtime.Ball.Areas = areas;
        }

        // ---- Ball

        void Throw()
        {
            Area area = Corgi.Brain.Playground ?? new Area(0, -600, 800, 0);
            if (playtime == null)
            {
                Ball ball = new Ball(new Vec((area.MinX + area.MaxX) / 2 + (random.NextDouble() - 0.5) * 400, (area.MinY + area.MaxY) / 2));
                ballWindow = new BallWindow();
                ballWindow.Window.OnPickUp = () => ball.PickUp();
                ballWindow.Window.OnLetGo = () => ball.LetGo();
                ballWindow.Window.OnPoke = Throw;
                ballWindow.Window.OnMenu = () => onMenu(Species.Corgi);
                playtime = new Playtime(ball, pets.Select(pet => pet.Brain));
                UpdateAreas();
                if (visible) ballWindow.Show(true);
            }
            Ball toy = playtime.Ball;
            if (toy.InMouth) return;
            toy.Scale = Corgi.Brain.Scale;
            toy.Density = Corgi.Brain.Density;
            double unit = Math.Max(toy.Scale, 0.7 * toy.Density), side = toy.Position.X > (area.MinX + area.MaxX) / 2 ? -1 : 1;
            toy.Toss(new Vec(side * (420 + random.NextDouble() * 480) * unit, (random.NextDouble() - 0.5) * 520 * unit), (380 + random.NextDouble() * 240) * unit);
        }

        void RemoveBall()
        {
            if (playtime == null) return;
            playtime.Stop();
            playtime = null;
            ballWindow.Dispose();
            ballWindow = null;
        }

        /// The pets changed; keep the same ball.
        void RestartPlaytime()
        {
            if (playtime == null) return;
            playtime.Stop();
            playtime = new Playtime(playtime.Ball, pets.Select(pet => pet.Brain));
        }

        // ---- Surroundings and memory

        void LookAround()
        {
            if (now >= ledgesAt)
            {
                ledgesAt = now + (pets.Any(pet => pet.Brain.Perch != null) ? 0.05 : 0.8);
                List<Ledge> ledges = FindLedges(130 * Corgi.Brain.Scale);
                foreach (Pet pet in pets) pet.Brain.SetLedges(ledges);
                corgiStatus = new PetStatus(Corgi.Brain.Mind);
                if (Cat != null) catStatus = new PetStatus(Cat.Brain.Mind);
            }
            if (now < saveAt) return;
            saveAt = now + 60;
            foreach (Pet pet in pets) pet.Brain.Mind.Hour = DateTime.Now.Hour;
            if (now > 5) Save();
        }

        void Save()
        {
            foreach (Pet pet in pets) settings.Remember(pet.Species, pet.Brain.Mind);
            if (duo != null) settings.Bond = duo.Bond;
        }

        /// Top edges of the open windows, front to back. Only position and size are read.
        static List<Ledge> FindLedges(double minimum)
        {
            List<KeyValuePair<int, Area>> windows = new List<KeyValuePair<int, Area>>();
            Native.EnumWindows((hwnd, data) =>
            {
                if (!Native.IsWindowVisible(hwnd) || Native.IsIconic(hwnd)) return true;
                int process, cloaked;
                Native.GetWindowThreadProcessId(hwnd, out process);
                if (process == Program.ProcessId) return true;
                // Windows of other virtual desktops and suspended apps are "cloaked", not hidden.
                if (Native.DwmGetNumber(hwnd, 14, out cloaked, 4) == 0 && cloaked != 0) return true;
                if ((Native.GetWindowLong(hwnd, -20) & (0x20 | 0x80)) != 0) return true; // click-through overlays and tool windows
                System.Text.StringBuilder name = new System.Text.StringBuilder(64);
                Native.GetClassName(hwnd, name, name.Capacity);
                string type = name.ToString();
                if (type == "Progman" || type == "WorkerW" || type.StartsWith("Shell_")) return true;
                Native.RECT r;
                if (Native.DwmGetFrame(hwnd, 9, out r, 16) != 0 || r.Right - r.Left < 180 || r.Bottom - r.Top < 90) return true;
                windows.Add(new KeyValuePair<int, Area>(unchecked((int)hwnd.ToInt64()), new Area(r.Left, -r.Bottom, r.Right, -r.Top)));
                return true;
            }, IntPtr.Zero);
            return Ledge.Visible(windows, minimum);
        }

        // ---- One frame

        void Tick(double dt)
        {
            Native.POINT mouse;
            Native.GetCursorPos(out mouse);
            Vec cursor = new Vec(mouse.X, -mouse.Y);
            bool leftDown = ReadButtons(mouse);
            if (react) Watch(leftDown);

            LookAround();
            double step = Math.Min(dt, 0.1);
            if (duo != null) duo.Tick(step);
            if (playtime != null) playtime.Tick(step, cursor);
            foreach (Pet pet in pets)
            {
                pet.Tick(dt, cursor, leftDown, scale);
                pet.Render();
            }
            if (ballWindow != null)
            {
                Ball ball = playtime.Ball;
                ball.Scale = Corgi.Brain.Scale;
                ball.Density = Corgi.Brain.Density;
                ballWindow.Render(ball, cursor, leftDown, Corgi.Icons);
            }
            Order();
            if (now < slowCheckAt) return;
            slowCheckAt = now + 3;
            UpdateAreas();
        }

        /// Whoever stands lower on the screen is closer to the viewer. Repeated now and then, because the
        /// taskbar and other topmost windows may have moved in front.
        void Order()
        {
            bool corgiFirst = corgiInFront;
            if (Cat != null)
            {
                double gap = Corgi.Brain.Position.Y - Cat.Brain.Position.Y;
                if (Math.Abs(gap) > 4) corgiFirst = gap < 0;
            }
            if (corgiFirst == corgiInFront && now < orderAt) return;
            corgiInFront = corgiFirst;
            orderAt = now + 2;
            if (ballWindow != null) Native.SetWindowPos(ballWindow.Window.Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);
            // The last one placed on top ends up in front.
            foreach (Pet pet in corgiFirst ? Enumerable.Reverse(pets) : pets)
                Native.SetWindowPos(pet.Window.Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010); // NOSIZE NOMOVE NOACTIVATE
        }

        /// Polled, because a global mouse hook would sit in the path of every mouse event on the system.
        bool ReadButtons(Native.POINT mouse)
        {
            bool swapped = Native.GetSystemMetrics(23) != 0; // SM_SWAPBUTTON
            bool left = Pressed(swapped ? 2 : 1, ref mouseLeft), right = Pressed(swapped ? 1 : 2, ref mouseRight);
            if (left || right)
            {
                int process;
                Native.GetWindowThreadProcessId(Native.WindowFromPoint(mouse), out process);
                if (process != Program.ProcessId) foreach (Pet pet in pets) pet.Brain.Click(left);
            }
            return mouseLeft;
        }

        static bool Pressed(int key, ref bool wasDown)
        {
            short state = Native.GetAsyncKeyState(key);
            bool down = state < 0, pressed = (down && !wasDown) || (!down && !wasDown && (state & 1) != 0);
            wasDown = down;
            return pressed;
        }

        // ---- Reactions

        /// Quick checks that need no waiting; the slow ones are in Watcher.
        void Watch(bool leftDown)
        {
            // Windows shows this helper window while files or other objects are dragged with their picture.
            if (leftDown && drag == null)
            {
                IntPtr image = Native.FindWindow("SysDragImage", null);
                if (image != IntPtr.Zero && Native.IsWindowVisible(image))
                {
                    drag = IsExplorer(Native.GetForegroundWindow());
                    React(new Happening(HappeningKind.DragStarted) { Files = drag.Value });
                }
            }
            else if (!leftDown) EndDrag();

            // Every press and release sends one message; only their number is used.
            int keys = Corgi.Window.KeyMessages / 2;
            if (keys > keysSeen) React(new Happening(HappeningKind.Keys) { Count = keys - keysSeen });
            keysSeen = keys;

            int copies = Native.GetClipboardSequenceNumber();
            if (copies != clipboard && now > 2) React(new Happening(HappeningKind.Copied));
            clipboard = copies;
        }

        void EndDrag()
        {
            if (drag == null) return;
            Corgi.Brain.React(new Happening(HappeningKind.DragEnded) { Files = drag.Value });
            drag = null;
        }

        static bool IsExplorer(IntPtr window)
        {
            int id;
            Native.GetWindowThreadProcessId(window, out id);
            try { using (Process process = Process.GetProcessById(id)) return process.ProcessName.ToLowerInvariant() == "explorer"; }
            catch (ArgumentException) { return false; } // already gone
        }

        /// The corgi does the hands-on jobs; either pet may comment on the rest.
        void React(Happening e)
        {
            if (!react || !visible) return;
            switch (e.Kind)
            {
                case HappeningKind.DragStarted:
                case HappeningKind.DragEnded:
                case HappeningKind.Keys:
                case HappeningKind.Copied: Corgi.Brain.React(e); break;
                case HappeningKind.WokeUp: foreach (Pet pet in pets) pet.Brain.React(e); break;
                default: pets[random.Next(pets.Count)].Brain.React(e); break;
            }
        }
    }

    /// One animal: its behaviour, its window and its pictures.
    sealed class Pet : IDisposable
    {
        public readonly Species Species;
        public readonly Brain Brain;
        public readonly LayeredWindow Window = new LayeredWindow();
        public readonly Bubble Bubble = new Bubble();
        readonly SpriteStore sprites;
        string lastPicture;
        const double GroundY = 84; // room below the feet, in points

        public Pet(Species species, Vec position)
        {
            sprites = new SpriteStore(species);
            Species = species;
            Brain = new Brain(position, species);
        }

        public Bitmap Icons { get { return sprites.Fx; } }
        public bool IsLively { get { return Brain.IsLively || Bubble.IsVisible; } }

        public void Show(bool on)
        {
            lastPicture = null;
            Native.ShowWindow(Window.Handle, on ? 4 : 0); // SW_SHOWNOACTIVATE, SW_HIDE
        }

        public void Resize(double scale)
        {
            double dpi = DpiAt(Brain.Position);
            if (Brain.Density == dpi && Brain.Scale == scale * dpi && Window.Width > 16) return;
            Brain.Density = dpi;
            Brain.Scale = scale * dpi;
            double cell = SpriteStore.CellPoints * scale;
            Window.SetSize((int)Math.Ceiling(Math.Max(440, cell * 2.6) * dpi), (int)Math.Ceiling((GroundY + cell + 90) * dpi));
            lastPicture = null;
        }

        static double DpiAt(Vec position)
        {
            int x, y;
            Native.POINT point = new Native.POINT((int)position.X, (int)-position.Y);
            return Native.GetDpiForMonitor(Native.MonitorFromPoint(point, 2), 0, out x, out y) == 0 ? x / 96.0 : 1;
        }

        public void Tick(double dt, Vec cursor, bool leftDown, double scale)
        {
            if (!leftDown) Window.EndPress();
            if (!Brain.IsHeld) Resize(scale);
            Brain.Tick(dt, cursor);
            Bubble.Tick(dt);
            // Clicks pass through to whatever is below, except while the cursor is on a pet that can be picked up.
            Window.SetClickThrough(!Window.IsPressed && !(Brain.Roams && !Brain.IsCarrying && !leftDown && Brain.IsTouching(cursor)));
        }

        // ---- Drawing

        public void Render()
        {
            Anim anim = Brain.Anim;
            bool directional = AnimInfo.IsDirectional(anim);
            bool mirrored = directional ? Brain.Direction > 8 : Brain.TrickMirrored;
            int row = directional ? (mirrored ? 16 - Brain.Direction : Brain.Direction) : 0;
            int feetX = (int)Math.Round(Brain.Position.X), feetY = (int)Math.Round(-(Brain.Position.Y + Brain.Lift));
            float dpi = (float)Brain.Density;
            int groundX = Window.Width / 2, groundY = Window.Height - (int)Math.Round(GroundY * dpi);
            int left = feetX - groundX, top = feetY - groundY;

            // Nothing to redraw while the pet just sits between two animation frames.
            string picture = IsLively ? null : string.Join(",", anim, row, Brain.Frame, mirrored, left, top);
            if (picture != null && picture == lastPicture) return;
            lastPicture = picture;

            Graphics g = Window.Graphics;
            g.ResetTransform();
            g.Clear(Color.Transparent);
            Prop prop = Brain.Prop;
            DrawFx(g, left, top, true);
            if (prop != null && prop.Behind) DrawProp(g, prop, left, top);
            DrawSprite(g, anim, row, mirrored, groundX, groundY);
            if (prop != null && !prop.Behind) DrawProp(g, prop, left, top);
            DrawFx(g, left, top, false);
            float tip = (float)(86 * Brain.Scale);
            Bubble.Draw(g, new PointF(groundX, groundY - tip), new PointF(groundX, groundY + 12 * dpi), new PointF(feetX, feetY),
                        Screen.FromPoint(new Point(feetX, feetY)).WorkingArea, dpi);
            Window.Present(left, top);
        }

        void DrawSprite(Graphics g, Anim anim, int row, bool mirrored, int groundX, int groundY)
        {
            // A mirrored view swaps the paws, so take the opposite sheet to raise the correct one.
            Anim source = !mirrored ? anim : anim == Anim.PawL ? Anim.PawR : anim == Anim.PawR ? Anim.PawL : anim;
            Bitmap sheet = sprites.Sheet(source);
            int w = sheet.Width / AnimInfo.Frames(anim), h = sheet.Height / AnimInfo.Rows(anim);
            float cell = (float)(SpriteStore.CellPoints * Brain.Scale), sy = (float)Brain.Squash, sx = 1 / (float)Math.Sqrt(Brain.Squash);
            GraphicsState state = g.Save();
            g.TranslateTransform(groundX, groundY);
            g.RotateTransform((float)(-Brain.Lean * 180 / Math.PI));
            g.ScaleTransform(mirrored ? -sx : sx, sy);
            g.DrawImage(sheet, new RectangleF(-cell / 2, -cell * (float)(1 - SpriteStore.GroundFraction), cell, cell),
                        new RectangleF(Brain.Frame * w, row * h, w, h), GraphicsUnit.Pixel);
            g.Restore(state);
        }

        void DrawFx(Graphics g, int left, int top, bool behind)
        {
            foreach (Particle p in Brain.Fx.Particles)
                if ((p.Kind == FxKind.Dust && !p.Front) == behind) DrawIcon(g, p.Kind, p.DrawX - left, -p.Position.Y - top, p.DrawSize, p.Angle, p.Opacity);
        }

        void DrawProp(Graphics g, Prop prop, int left, int top)
        {
            DrawIcon(g, prop.Kind, prop.Position.X - left, -prop.Position.Y - top, prop.Size, prop.Angle, 1);
        }

        void DrawIcon(Graphics g, FxKind kind, double x, double y, double drawSize, double angle, double opacity)
        {
            Bitmap fx = sprites.Fx;
            int cell = fx.Height, size = (int)Math.Round(drawSize);
            if (size < 1) return;
            GraphicsState state = g.Save();
            g.TranslateTransform((float)x, (float)y);
            g.RotateTransform((float)(-angle * 180 / Math.PI));
            using (ImageAttributes fade = new ImageAttributes())
            {
                fade.SetColorMatrix(new ColorMatrix { Matrix33 = (float)opacity });
                g.DrawImage(fx, new Rectangle(-size / 2, -size / 2, size, size), (int)kind * cell, 0, cell, cell, GraphicsUnit.Pixel, fade);
            }
            g.Restore(state);
        }

        public void Dispose()
        {
            Window.Dispose();
            Bubble.Dispose();
            sprites.Dispose();
        }
    }

    /// Needs and current thought of one pet, copied for the control panel.
    sealed class PetStatus
    {
        public readonly double Food = 0.75, Energy = 0.85, Fun = 0.6, Love = 0.5;
        public readonly string Thought = "";
        public PetStatus() { }
        public PetStatus(Mind mind)
        {
            Food = mind.Food;
            Energy = mind.Energy;
            Fun = mind.Fun;
            Love = mind.Love;
            Thought = mind.Thought;
        }
    }

    /// Small window for the ball and its shadow.
    sealed class BallWindow : IDisposable
    {
        public readonly LayeredWindow Window = new LayeredWindow();

        public void Show(bool on) { Native.ShowWindow(Window.Handle, on ? 4 : 0); }

        public void Render(Ball ball, Vec cursor, bool leftDown, Bitmap icons)
        {
            if (!leftDown) Window.EndPress();
            Window.SetClickThrough(!Window.IsPressed && (leftDown || !ball.IsTouching(cursor)));
            double r = ball.Radius, lift = Math.Min(ball.Height, 220 * ball.Density);
            int floor = (int)(r * 2.2), width = (int)(r * 6), height = (int)(floor + 220 * ball.Density + r * 5);
            Window.SetSize(width, height);
            int left = (int)Math.Round(ball.Position.X) - width / 2;
            int top = (int)Math.Round(-(ball.Position.Y + ball.Height - lift)) + floor - height;

            Graphics g = Window.Graphics;
            g.ResetTransform();
            g.Clear(Color.Transparent);
            if (!ball.InMouth)
            {
                float ground = height - floor, fade = (float)Math.Max(0.25, 1 - lift / (200 * ball.Density));
                float sw = (float)(r * 2.1) * fade, sh = (float)(r * 0.8) * fade;
                using (Brush shadow = new SolidBrush(Color.FromArgb((int)(66 * fade), 30, 20, 26))) g.FillEllipse(shadow, width / 2f - sw / 2, ground - sh / 2, sw, sh);
                int cell = icons.Height;
                float side = (float)(r * 3.6); // the icon has a rim around the ball itself
                g.TranslateTransform(width / 2f, (float)(ground - lift - r));
                g.RotateTransform((float)(-ball.Angle * 180 / Math.PI));
                g.DrawImage(icons, new RectangleF(-side / 2, -side / 2, side, side), new RectangleF((int)FxKind.Ball * cell, 0, cell, cell), GraphicsUnit.Pixel);
            }
            Window.Present(left, top);
        }

        public void Dispose() { Window.Dispose(); }
    }

    /// Borderless per-pixel-alpha window backed by a DIB that GDI+ draws into. Position and picture reach the
    /// compositor in a single call, so a pet never tears or lags behind its window.
    sealed class LayeredWindow : NativeWindow, IDisposable
    {
        const int ExStyleIndex = -20, Transparent = 0x20;

        public Action OnPickUp = delegate { }, OnLetGo = delegate { }, OnPoke = delegate { }, OnMenu = delegate { };
        public bool IsPressed { get; private set; }
        public int KeyMessages { get; private set; }

        readonly IntPtr dc = Native.CreateCompatibleDC(IntPtr.Zero);
        IntPtr dib, oldObject;
        Bitmap surface;
        bool isDragging, clickThrough = true;
        Native.POINT pressedAt;

        public Graphics Graphics { get; private set; }
        public int Width { get; private set; }
        public int Height { get; private set; }

        public LayeredWindow()
        {
            CreateHandle(new CreateParams
            {
                Caption = "Corgi Cursor",
                Style = unchecked((int)0x80000000),                             // WS_POPUP
                ExStyle = 0x80000 | Transparent | 0x80 | 0x8 | 0x08000000       // LAYERED TRANSPARENT TOOLWINDOW TOPMOST NOACTIVATE
            });
            SetSize(16, 16);
        }

        // ---- Mouse

        public void SetClickThrough(bool on)
        {
            if (on == clickThrough) return;
            clickThrough = on;
            int style = Native.GetWindowLong(Handle, ExStyleIndex);
            Native.SetWindowLong(Handle, ExStyleIndex, on ? style | Transparent : style & ~Transparent);
        }

        /// Asks Windows to report that a key was used anywhere. The messages are counted, never opened.
        public void CountKeys()
        {
            Native.RAWINPUTDEVICE keyboard = new Native.RAWINPUTDEVICE { UsagePage = 1, Usage = 6, Flags = 0x100, Target = Handle }; // RIDEV_INPUTSINK
            Native.RegisterRawInputDevices(new[] { keyboard }, 1, Marshal.SizeOf(typeof(Native.RAWINPUTDEVICE)));
        }

        protected override void WndProc(ref Message m)
        {
            switch (m.Msg)
            {
                case 0x0021: // WM_MOUSEACTIVATE: keep the focus where it is
                    m.Result = new IntPtr(3);
                    return;
                case 0x0020: // WM_SETCURSOR
                    Cursor.Current = IsPressed ? Cursors.SizeAll : Cursors.Hand;
                    m.Result = new IntPtr(1);
                    return;
                case 0x0201: // WM_LBUTTONDOWN
                    IsPressed = true;
                    isDragging = false;
                    Native.GetCursorPos(out pressedAt);
                    Native.SetCapture(Handle);
                    return;
                case 0x0200: // WM_MOUSEMOVE
                    if (!IsPressed || isDragging) return;
                    Native.POINT mouse;
                    Native.GetCursorPos(out mouse);
                    if (Math.Abs(mouse.X - pressedAt.X) + Math.Abs(mouse.Y - pressedAt.Y) < 6) return;
                    isDragging = true;
                    OnPickUp();
                    return;
                case 0x0202: // WM_LBUTTONUP
                    EndPress();
                    return;
                case 0x0205: // WM_RBUTTONUP
                    OnMenu();
                    return;
                case 0x00FF: // WM_INPUT
                    KeyMessages++;
                    break;
            }
            base.WndProc(ref m);
        }

        /// Also called when the button turns out to be up although no message arrived.
        public void EndPress()
        {
            if (!IsPressed) return;
            IsPressed = false;
            Native.ReleaseCapture();
            if (isDragging) { isDragging = false; OnLetGo(); }
            else OnPoke();
        }

        // ---- Picture

        public void SetSize(int width, int height)
        {
            if (width == Width && height == Height) return;
            Native.BITMAPINFO info = new Native.BITMAPINFO { Size = 40, Width = width, Height = -height, Planes = 1, BitCount = 32 };
            IntPtr bits, next = Native.CreateDIBSection(IntPtr.Zero, ref info, 0, out bits, IntPtr.Zero, 0);
            if (next == IntPtr.Zero) throw new OutOfMemoryException("CreateDIBSection failed");
            FreeSurface();
            dib = next;
            oldObject = Native.SelectObject(dc, dib);
            surface = new Bitmap(width, height, width * 4, PixelFormat.Format32bppPArgb, bits);
            Graphics = Graphics.FromImage(surface);
            Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            Graphics.InterpolationMode = InterpolationMode.HighQualityBilinear;
            Graphics.PixelOffsetMode = PixelOffsetMode.HighQuality;
            Width = width;
            Height = height;
        }

        public void Present(int left, int top)
        {
            Graphics.Flush(FlushIntention.Sync);
            Native.POINT position = new Native.POINT(left, top), origin = new Native.POINT(0, 0);
            Native.SIZE size = new Native.SIZE(Width, Height);
            Native.BLENDFUNCTION blend = new Native.BLENDFUNCTION { Alpha = 255, Format = 1 }; // AC_SRC_OVER, AC_SRC_ALPHA
            Native.UpdateLayeredWindow(Handle, IntPtr.Zero, ref position, ref size, dc, ref origin, 0, ref blend, 2);
        }

        void FreeSurface()
        {
            if (dib == IntPtr.Zero) return;
            Graphics.Dispose();
            surface.Dispose();
            Native.SelectObject(dc, oldObject);
            Native.DeleteObject(dib);
            dib = IntPtr.Zero;
        }

        public void Dispose()
        {
            FreeSurface();
            Native.DeleteDC(dc);
            DestroyHandle();
        }
    }
}
