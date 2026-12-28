using System;
using System.Diagnostics;
using System.Globalization;
using System.Reflection;
using System.Runtime.Versioning;
using System.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

[assembly: AssemblyTitle("Corgi Cursor")]
[assembly: AssemblyProduct("Corgi Cursor")]
[assembly: AssemblyVersion("0.4.0.0")]
// Turns on per-monitor DPI in WPF; without it csc-built programs get .NET 4.0 behaviour.
[assembly: TargetFramework(".NETFramework,Version=v4.7.2")]

namespace CorgiCursor
{
    static class Program
    {
        public static readonly int ProcessId = Process.GetCurrentProcess().Id;

        [STAThread]
        static void Main()
        {
            bool first;
            using (Mutex single = new Mutex(true, "CorgiCursor.SingleInstance", out first))
            {
                if (!first) return;
                try { Run(); }
                catch (Exception error) { Fail(error); }
            }
        }

        static void Run()
        {
            Settings settings = new Settings();
            System.Windows.Application app = new System.Windows.Application { ShutdownMode = System.Windows.ShutdownMode.OnExplicitShutdown };
            ControlPanel panel = null;
            Overlay overlay = new Overlay(settings, species => app.Dispatcher.BeginInvoke(new Action(() => { if (panel != null) panel.ShowFor(species); })));
            panel = new ControlPanel(settings, overlay);

            Forms.ContextMenuStrip menu = new Forms.ContextMenuStrip();
            menu.Items.Add("Bảng điều khiển", null, delegate { panel.Toggle(); });
            menu.Items.Add("Giấu đi / gọi ra", null, delegate { panel.ToggleCorgi(); });
            menu.Items.Add(new Forms.ToolStripSeparator());
            menu.Items.Add("Thoát", null, delegate { app.Shutdown(); });
            using (Forms.NotifyIcon tray = new Forms.NotifyIcon())
            {
                tray.Icon = System.Drawing.Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location);
                tray.Text = "Corgi Cursor";
                tray.ContextMenuStrip = menu;
                tray.MouseUp += (s, e) => { if (e.Button == Forms.MouseButtons.Left) panel.Toggle(); };
                tray.Visible = true;
                app.Run();
                tray.Visible = false;
            }
            overlay.Stop();
        }

        public static void Fail(Exception error)
        {
            Forms.MessageBox.Show(error.ToString(), "Corgi Cursor gặp lỗi", Forms.MessageBoxButtons.OK, Forms.MessageBoxIcon.Error);
            Environment.Exit(1);
        }
    }

    /// Stored in HKEY_CURRENT_USER\Software\CorgiCursor.
    sealed class Settings
    {
        const string Key = @"HKEY_CURRENT_USER\Software\CorgiCursor";
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

        public static readonly double[] Scales = { 0.35, 0.5, 0.75, 1, 1.35, 1.8 };

        public double Scale
        {
            get
            {
                double value;
                string text = Registry.GetValue(Key, "scale", "1") as string;
                bool ok = double.TryParse(text, NumberStyles.Float, CultureInfo.InvariantCulture, out value);
                return ok && Array.IndexOf(Scales, value) >= 0 ? value : 1;
            }
            set { Registry.SetValue(Key, "scale", value.ToString(CultureInfo.InvariantCulture)); }
        }

        public bool Talk { get { return Flag("talk"); } set { SetFlag("talk", value); } }
        public bool AutoTricks { get { return Flag("tricks"); } set { SetFlag("tricks", value); } }

        public bool React { get { return Flag("react"); } set { SetFlag("react", value); } }
        public bool Cat { get { return Flag("cat"); } set { SetFlag("cat", value); } }

        /// Off: the corgi wanders freely. On: it chases the cursor.
        public bool Follow { get { return !Flag("free"); } set { SetFlag("free", !value); } }

        // ---- Memory of the pets, saved from the overlay thread

        static double Number(string name, double fallback)
        {
            double value;
            string text = Registry.GetValue(Key, name, null) as string;
            return text != null && double.TryParse(text, NumberStyles.Float, CultureInfo.InvariantCulture, out value) ? value : fallback;
        }

        static void SetNumber(string name, double value) { Registry.SetValue(Key, name, value.ToString("R", CultureInfo.InvariantCulture)); }

        public double Bond { get { return Math.Min(Math.Max(Number("bond", 0.5), 0), 1); } set { SetNumber("bond", value); } }

        public void Remember(Species species, Mind mind)
        {
            string p = species.ToString().ToLowerInvariant() + ".";
            SetNumber(p + "food", mind.Food);
            SetNumber(p + "energy", mind.Energy);
            SetNumber(p + "fun", mind.Fun);
            SetNumber(p + "love", mind.Love);
            SetNumber(p + "placeX", mind.Favorite != null ? mind.Favorite.Value.X : double.NaN);
            SetNumber(p + "placeY", mind.Favorite != null ? mind.Favorite.Value.Y : double.NaN);
            SetNumber(p + "time", (DateTime.UtcNow - new DateTime(2020, 1, 1)).TotalHours);
        }

        public void Recall(Species species, Mind mind)
        {
            string p = species.ToString().ToLowerInvariant() + ".";
            double time = Number(p + "time", double.NaN), x = Number(p + "placeX", double.NaN), y = Number(p + "placeY", double.NaN);
            if (double.IsNaN(time)) return;
            mind.Food = Number(p + "food", mind.Food);
            mind.Energy = Number(p + "energy", mind.Energy);
            mind.Fun = Number(p + "fun", mind.Fun);
            mind.Love = Number(p + "love", mind.Love);
            if (!double.IsNaN(x) && !double.IsNaN(y)) mind.Favorite = new Vec(x, y);
            mind.CatchUp((DateTime.UtcNow - new DateTime(2020, 1, 1)).TotalHours - time);
        }

        public bool StartWithWindows
        {
            get { using (RegistryKey run = Registry.CurrentUser.OpenSubKey(RunKey)) return run != null && run.GetValue("CorgiCursor") != null; }
            set
            {
                using (RegistryKey run = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (value) run.SetValue("CorgiCursor", "\"" + Assembly.GetExecutingAssembly().Location + "\"");
                    else run.DeleteValue("CorgiCursor", false);
                }
            }
        }

        public static bool SystemUsesDarkMode()
        {
            object light = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1);
            return light is int && (int)light == 0;
        }

        static bool Flag(string name) { object value = Registry.GetValue(Key, name, 1); return !(value is int) || (int)value != 0; }
        static void SetFlag(string name, bool on) { Registry.SetValue(Key, name, on ? 1 : 0); }
    }
}
