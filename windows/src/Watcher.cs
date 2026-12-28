using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace CorgiCursor
{
    /// Notices apps, disks, power and load on a background thread, because these checks are slow.
    /// Only names and numbers are looked at, never the content of files, windows or the clipboard.
    sealed class Watcher
    {
        readonly Action<Happening> onEvent;
        volatile bool quit;
        Dictionary<int, string> apps;
        Dictionary<string, string> disks;
        bool? plugged;
        bool warnedLowBattery;
        ulong lastIdle, lastTotal;
        int hotChecks;
        DateTime quietCpuUntil;

        const int Interval = 2500;

        public Watcher(Action<Happening> onEvent)
        {
            this.onEvent = onEvent;
            new Thread(Run) { IsBackground = true, Name = "Watcher", Priority = ThreadPriority.BelowNormal }.Start();
        }

        public void Stop() { quit = true; }

        void Run()
        {
            DateTime last = DateTime.UtcNow;
            while (!quit)
            {
                // Threads stand still while the machine sleeps, so a big gap means it just woke up.
                if ((DateTime.UtcNow - last).TotalSeconds > 60) onEvent(new Happening(HappeningKind.WokeUp));
                last = DateTime.UtcNow;
                Check(CheckApps);
                Check(CheckDisks);
                Check(CheckPower);
                Check(CheckLoad);
                Thread.Sleep(Interval);
            }
        }

        /// Processes and drives may vanish in the middle of a check; try again next time.
        static void Check(Action check)
        {
            try { check(); }
            catch (Exception error) { Debug.WriteLine(error); }
        }

        void CheckApps()
        {
            Dictionary<int, string> now = new Dictionary<int, string>();
            foreach (Process process in Process.GetProcesses())
                using (process)
                {
                    if (process.Id == Program.ProcessId) continue;
                    string known;
                    if (apps != null && apps.TryGetValue(process.Id, out known)) { now[process.Id] = known; continue; }
                    if (process.MainWindowHandle == IntPtr.Zero || process.MainWindowTitle.Length == 0) continue;
                    now[process.Id] = process.ProcessName;
                }
            if (apps != null)
            {
                // Several processes may belong to one app; only the first and the last one count.
                HashSet<string> before = new HashSet<string>(apps.Values), after = new HashSet<string>(now.Values);
                string opened = after.FirstOrDefault(name => !before.Contains(name) && !IsSystem(name));
                string closed = before.FirstOrDefault(name => !after.Contains(name) && !IsSystem(name));
                if (opened != null) onEvent(new Happening(HappeningKind.AppOpened) { App = KindOf(opened), Name = Title(opened) });
                else if (closed != null) onEvent(new Happening(HappeningKind.AppClosed) { Name = Title(closed) });
            }
            apps = now;
        }

        static bool IsSystem(string name)
        {
            string id = name.ToLowerInvariant();
            return new[] { "explorer", "applicationframehost", "textinputhost", "searchhost", "searchapp", "startmenuexperiencehost", "shellexperiencehost",
                           "lockapp", "systemsettings", "conhost", "powershell", "cmd", "taskmgr", "dwm" }.Contains(id);
        }

        static string Title(string name) { return char.ToUpperInvariant(name[0]) + name.Substring(1); }

        static AppKind KindOf(string name)
        {
            string id = name.ToLowerInvariant();
            if (Has(id, "spotify", "itunes", "zing", "vlc", "music", "wmplayer")) return AppKind.Music;
            if (Has(id, "zalo", "messenger", "telegram", "whatsapp", "discord", "slack", "viber", "teams", "skype")) return AppKind.Chat;
            if (Has(id, "steam", "minecraft", "roblox", "epicgames", "league", "valorant", "garena")) return AppKind.Game;
            if (Has(id, "figma", "photoshop", "illustrator", "blender", "canva", "lightroom", "premiere", "afterfx", "capcut", "mspaint")) return AppKind.Art;
            if (Has(id, "devenv", "cursor", "idea", "pycharm", "webstorm", "rider", "studio64", "sublime", "windowsterminal", "docker", "notepad++") || id == "code") return AppKind.Code;
            if (Has(id, "winword", "excel", "powerpnt", "outlook", "notion", "onenote")) return AppKind.Office;
            if (Has(id, "chrome", "msedge", "firefox", "brave", "opera", "coccoc", "browser")) return AppKind.Browser;
            return AppKind.Other;
        }

        static bool Has(string id, params string[] words) { return words.Any(word => id.Contains(word)); }

        void CheckDisks()
        {
            Dictionary<string, string> now = new Dictionary<string, string>();
            foreach (DriveInfo drive in DriveInfo.GetDrives())
                if (drive.DriveType != DriveType.Network && drive.DriveType != DriveType.CDRom && drive.IsReady)
                    now[drive.Name] = drive.VolumeLabel.Length > 0 ? drive.VolumeLabel : drive.Name.TrimEnd('\\');
            if (disks != null)
            {
                string added = now.Keys.FirstOrDefault(key => !disks.ContainsKey(key));
                if (added != null) onEvent(new Happening(HappeningKind.DiskAdded) { Name = now[added] });
                else if (disks.Keys.Any(key => !now.ContainsKey(key))) onEvent(new Happening(HappeningKind.DiskRemoved));
            }
            disks = now;
        }

        void CheckPower()
        {
            PowerStatus power = SystemInformation.PowerStatus;
            if (power.PowerLineStatus == PowerLineStatus.Unknown || power.BatteryChargeStatus.HasFlag(BatteryChargeStatus.NoSystemBattery)) return;
            bool on = power.PowerLineStatus == PowerLineStatus.Online;
            if (plugged != null && plugged != on) onEvent(new Happening(on ? HappeningKind.PluggedIn : HappeningKind.Unplugged));
            plugged = on;
            if (on) warnedLowBattery = false;
            else if (power.BatteryLifePercent <= 0.15f && !warnedLowBattery)
            {
                warnedLowBattery = true;
                onEvent(new Happening(HappeningKind.BatteryLow));
            }
        }

        void CheckLoad()
        {
            ulong idle, kernel, user;
            if (!GetSystemTimes(out idle, out kernel, out user)) return;
            ulong total = kernel + user; // kernel time includes idle time
            if (lastTotal != 0 && total > lastTotal)
                hotChecks = 1 - (double)(idle - lastIdle) / (total - lastTotal) > 0.85 ? hotChecks + 1 : 0;
            lastIdle = idle;
            lastTotal = total;
            if (hotChecks < 5 || DateTime.UtcNow < quietCpuUntil) return;
            quietCpuUntil = DateTime.UtcNow.AddMinutes(10);
            onEvent(new Happening(HappeningKind.BusyMachine));
        }

        // FILETIME is two 32-bit halves, low first, which is a little-endian ulong.
        [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out ulong idle, out ulong kernel, out ulong user);
    }
}
