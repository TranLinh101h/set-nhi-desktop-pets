using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace CorgiCursor
{
    /// The window that opens from the tray icon. Same layout as ControlPanel.swift; built in code because
    /// the compiler inside Windows cannot process XAML files.
    sealed class ControlPanel : Window
    {
        static readonly TrickItem Resting = new TrickItem(Trick.None, "", Anim.Sit, 1);
        static readonly Game[] Games = { Game.Chase, Game.Box, Game.Brawl, Game.Ambush, Game.Race, Game.Cuddle, Game.Hug };

        readonly Settings settings;
        readonly Overlay overlay;
        readonly Image stage = new Image { Width = 118, Height = 118, Margin = new Thickness(6, 4, 4, -10) };
        readonly TextBlock title, hint;
        readonly UniformGrid grid = new UniformGrid { Columns = 5, Margin = new Thickness(-3, 9, -3, 9) };
        readonly DispatcherTimer animation = new DispatcherTimer(DispatcherPriority.Render);
        readonly Button visibility;
        readonly Image[] thumbs = new Image[Tricks.Menu.Length];
        readonly StackPanel chips = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 6, 0, 0) };
        readonly UniformGrid games = new UniformGrid { Columns = 4, Margin = new Thickness(-3, 5, -3, -6) };
        readonly Border[] bars = new Border[4];
        readonly DispatcherTimer refresh = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
        Button hugButton, awayButton;
        bool hasBall;
        Button corgiChip, catChip;
        Species chosen = Species.Corgi;
        ImageSource[] frames;
        TrickItem playing;
        int frame;
        bool corgiVisible = true;
        DateTime hiddenAt;

        readonly Brush background, card, line, ink, soft, stageBrush;
        static readonly Brush Accent = Solid(0xF19A41), OnAccent = Solid(0x40210F);

        public ControlPanel(Settings settings, Overlay overlay)
        {
            this.settings = settings;
            this.overlay = overlay;
            bool dark = Settings.SystemUsesDarkMode();
            background = Solid(dark ? 0x2B201A : 0xFFF8EC);
            card = Solid(dark ? 0x3A2C24 : 0xFFFFFF);
            line = Solid(dark ? 0x4C3A2F : 0xF0DFC6);
            ink = Solid(dark ? 0xFBEBD8 : 0x4A2A1A);
            soft = Solid(dark ? 0xC9AD97 : 0x7E5C48);
            stageBrush = new LinearGradientBrush(Rgb(dark ? 0x6B4526 : 0xFFD9A3), Rgb(dark ? 0x4A3223 : 0xFFEBCB), 90);

            Title = "Corgi Cursor";
            WindowStyle = WindowStyle.None;
            AllowsTransparency = true;
            Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            Topmost = true;
            Width = 430;
            SizeToContent = SizeToContent.Height;
            FontFamily = new FontFamily("Segoe UI Variable Text, Segoe UI");
            FontSize = 13;
            Foreground = ink;
            UseLayoutRounding = true;
            RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);

            title = new TextBlock { FontSize = 20, FontWeight = FontWeights.Bold };
            hint = new TextBlock { FontSize = 12, Foreground = soft, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 2, 0, 0) };
            visibility = LinkButton("Giấu đi", ToggleCorgi);

            StackPanel content = new StackPanel { Margin = new Thickness(14) };
            content.Children.Add(BuildStage());
            content.Children.Add(BuildMoods());
            BuildGames();
            content.Children.Add(games);
            BuildGrid();
            content.Children.Add(grid);
            content.Children.Add(BuildSizes());
            content.Children.Add(BuildToggles());
            DockPanel footer = new DockPanel { Margin = new Thickness(2, 10, 2, 0), LastChildFill = false };
            Button exit = LinkButton("Thoát", () => Application.Current.Shutdown());
            DockPanel.SetDock(exit, Dock.Right);
            footer.Children.Add(visibility);
            footer.Children.Add(exit);
            content.Children.Add(footer);

            Content = new Border
            {
                Margin = new Thickness(16),
                CornerRadius = new CornerRadius(18),
                Background = background,
                BorderBrush = line,
                BorderThickness = new Thickness(1),
                Child = content,
                Effect = new DropShadowEffect { BlurRadius = 16, ShadowDepth = 3, Opacity = 0.28, Direction = 270 }
            };

            Choose(Species.Corgi);
            UpdateTogether();
            animation.Tick += delegate { NextFrame(); };
            refresh.Tick += delegate { ShowStatus(); };
            Deactivated += delegate { HidePanel(); };
            PreviewKeyDown += (s, e) => { if (e.Key == Key.Escape) HidePanel(); };
        }

        // ---- Showing and hiding

        public void Toggle()
        {
            // Clicking the tray icon first takes the focus away, which already closed the panel.
            if (IsVisible || (DateTime.Now - hiddenAt).TotalMilliseconds < 250) HidePanel();
            else ShowPanel();
        }

        /// Opens the panel with the pet that was right-clicked selected.
        public void ShowFor(Species species)
        {
            Choose(species);
            if (!IsVisible) ShowPanel();
        }

        void ShowPanel()
        {
            Play(Resting);
            Opacity = 0;
            Show();
            UpdateLayout();
            Rect area = SystemParameters.WorkArea;
            Left = area.Right - ActualWidth;
            double top = area.Bottom - ActualHeight;
            Activate();
            Duration time = new Duration(TimeSpan.FromMilliseconds(160));
            BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, time));
            BeginAnimation(TopProperty, new DoubleAnimation(top + 14, top, time) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
            animation.Start();
            ShowStatus();
            refresh.Start();
        }

        void HidePanel()
        {
            if (!IsVisible) return;
            hiddenAt = DateTime.Now;
            animation.Stop();
            refresh.Stop();
            playing = null;
            frames = null;
            Hide();
        }

        public void ToggleCorgi()
        {
            corgiVisible = !corgiVisible;
            overlay.SetVisible(corgiVisible);
            visibility.Content = corgiVisible ? "Giấu đi" : "Gọi ra";
            grid.IsEnabled = corgiVisible;
            grid.Opacity = corgiVisible ? 1 : 0.45;
            UpdateTogether();
        }

        // ---- Stage

        UIElement BuildStage()
        {
            StackPanel words = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 12, 0) };
            words.Children.Add(title);
            words.Children.Add(hint);
            corgiChip = Chip("Corgi", Species.Corgi);
            catChip = Chip("Mèo", Species.Cat);
            chips.Children.Add(corgiChip);
            chips.Children.Add(catChip);
            words.Children.Add(chips);
            DockPanel row = new DockPanel();
            DockPanel.SetDock(stage, Dock.Left);
            row.Children.Add(stage);
            row.Children.Add(words);
            return new Border { Height = 120, CornerRadius = new CornerRadius(14), Background = stageBrush, Child = row };
        }

        Button Chip(string label, Species species)
        {
            Button chip = Plain(new Button { Content = label, FontSize = 12, FontWeight = FontWeights.SemiBold, BorderThickness = new Thickness(0),
                                             Padding = new Thickness(12, 2, 12, 4), Margin = new Thickness(0, 0, 5, 0) }, 11);
            chip.Click += delegate { Choose(species); };
            return chip;
        }

        /// Selects the pet the trick buttons are for.
        void Choose(Species species)
        {
            chosen = species == Species.Cat && settings.Cat ? Species.Cat : Species.Corgi;
            bool cat = chosen == Species.Cat;
            corgiChip.Background = cat ? card : Accent;
            corgiChip.Foreground = cat ? soft : OnAccent;
            catChip.Background = cat ? Accent : card;
            catChip.Foreground = cat ? OnAccent : soft;
            BitmapSource sheet = LoadImage(Path.Combine(SpriteStore.Folder, cat ? "cat_thumbs.png" : "thumbs.png"));
            int size = sheet.PixelHeight;
            for (int i = 0; i < thumbs.Length; i++) thumbs[i].Source = Crop(sheet, new Int32Rect(i * size, 0, size, size));
            playing = null;
            if (IsVisible) Play(Resting);
        }

        /// The games need two free pets.
        void UpdateTogether()
        {
            Visibility shown = settings.Cat ? Visibility.Visible : Visibility.Collapsed;
            chips.Visibility = shown;
            // The ball works with one pet, everything else needs both.
            foreach (UIElement child in games.Children) child.Visibility = shown;
            games.Children[0].Visibility = Visibility.Visible;
            awayButton.Visibility = hasBall ? Visibility.Visible : Visibility.Collapsed;
            if (hasBall) hugButton.Visibility = Visibility.Collapsed; // keeps the grid at two rows
            games.IsEnabled = corgiVisible && !settings.Follow;
            games.Opacity = games.IsEnabled ? 1 : 0.45;
        }

        void BuildGames()
        {
            Button ball = WideButton("Ném bóng", () => { overlay.ThrowBall(); hasBall = true; UpdateTogether(); });
            ball.Background = Accent;
            ball.BorderBrush = Accent;
            ball.Foreground = OnAccent;
            awayButton = WideButton("Cất bóng", () => { overlay.PutBallAway(); hasBall = false; UpdateTogether(); });
            games.Children.Add(ball);
            games.Children.Add(awayButton);
            foreach (Game each in Games)
            {
                Game game = each;
                Button button = WideButton(Duo.Title(game), () => overlay.Play(game));
                if (game == Game.Hug) hugButton = button;
                games.Children.Add(button);
            }
        }

        Button WideButton(string label, Action action)
        {
            Button button = Plain(new Button { Content = label, FontSize = 12, FontWeight = FontWeights.SemiBold, Height = 28, Margin = new Thickness(3),
                                               Foreground = ink, Background = card, BorderBrush = line, BorderThickness = new Thickness(1) }, 10);
            button.Click += delegate { action(); Bounce(button); };
            return button;
        }

        // ---- Needs

        const double BarWidth = 86;

        UIElement BuildMoods()
        {
            string[] names = { "No bụng", "Năng lượng", "Vui", "Thân thiết" };
            int[] colors = { 0xF19A41, 0x5AA9E6, 0x7BC86C, 0xF0687C };
            UniformGrid row = new UniformGrid { Rows = 1, Margin = new Thickness(2, 10, 0, 0) };
            for (int i = 0; i < names.Length; i++)
            {
                bars[i] = new Border { Height = 6, CornerRadius = new CornerRadius(3), Background = Solid(colors[i]), HorizontalAlignment = HorizontalAlignment.Left, Width = 6 };
                StackPanel cell = new StackPanel();
                cell.Children.Add(new TextBlock { Text = names[i], FontSize = 11, Foreground = soft, Margin = new Thickness(0, 0, 0, 3) });
                cell.Children.Add(new Border { Height = 6, Width = BarWidth, CornerRadius = new CornerRadius(3), Background = line, HorizontalAlignment = HorizontalAlignment.Left, Child = bars[i] });
                row.Children.Add(cell);
            }
            return row;
        }

        void ShowStatus()
        {
            PetStatus status = overlay.StatusOf(chosen);
            double[] values = { status.Food, status.Energy, status.Fun, status.Love };
            for (int i = 0; i < bars.Length; i++) bars[i].Width = Math.Max(6, BarWidth * values[i]);
            if (playing == Resting) hint.Text = status.Thought;
        }

        /// Loads the sheet off the UI thread, then plays it on the stage.
        async void Play(TrickItem item)
        {
            if (playing == item) return;
            playing = item;
            title.Text = item == Resting ? (chosen == Species.Cat ? "Mèo ngố" : "Corgi") : item.Title;
            Species species = chosen;
            hint.Text = item == Resting ? overlay.StatusOf(chosen).Thought : "Bấm để xem em diễn.";
            ImageSource[] loaded;
            try { loaded = await Task.Run(() => LoadFrames(species, item)); }
            catch (IOException) { return; }
            if (playing != item || chosen != species) return; // the mouse has moved on
            frames = loaded;
            frame = 0;
            animation.Interval = TimeSpan.FromSeconds(1 / AnimInfo.Fps(item.Anim));
            stage.Source = frames[0];
        }

        static ImageSource[] LoadFrames(Species species, TrickItem item)
        {
            BitmapSource sheet = LoadImage(Path.Combine(SpriteStore.Folder, AnimInfo.FileName(species, item.Anim)));
            int count = AnimInfo.Frames(item.Anim), w = sheet.PixelWidth / count, h = sheet.PixelHeight / AnimInfo.Rows(item.Anim);
            ImageSource[] result = new ImageSource[count];
            for (int i = 0; i < count; i++) result[i] = Crop(sheet, new Int32Rect(i * w, item.Row * h, w, h));
            return result;
        }

        static BitmapSource LoadImage(string path)
        {
            BitmapImage image = new BitmapImage();
            image.BeginInit();
            image.CacheOption = BitmapCacheOption.OnLoad;
            image.UriSource = new Uri(path);
            image.EndInit();
            image.Freeze();
            return image;
        }

        static ImageSource Crop(BitmapSource sheet, Int32Rect rect)
        {
            // WriteableBitmap copies the pixels, so the big sheet can be released.
            WriteableBitmap cell = new WriteableBitmap(new CroppedBitmap(sheet, rect));
            cell.Freeze();
            return cell;
        }

        void NextFrame()
        {
            if (frames == null) return;
            frame = (frame + 1) % frames.Length;
            stage.Source = frames[frame];
        }

        // ---- Trick buttons

        void BuildGrid()
        {
            for (int i = 0; i < Tricks.Menu.Length; i++)
            {
                TrickItem item = Tricks.Menu[i];
                StackPanel face = new StackPanel { Margin = new Thickness(0, 0, 0, 6) };
                thumbs[i] = new Image { Width = 50, Height = 50 };
                face.Children.Add(thumbs[i]);
                face.Children.Add(new TextBlock { Text = item.Title, FontSize = 11, FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center });

                Button button = Plain(new Button { Content = face, Foreground = ink, Margin = new Thickness(3), Background = card, BorderBrush = line, BorderThickness = new Thickness(1.5) }, 11);
                button.Click += delegate { overlay.Perform(chosen, item.Trick); Bounce(button); };
                button.MouseEnter += delegate { button.BorderBrush = Accent; Play(item); };
                button.MouseLeave += delegate { button.BorderBrush = line; if (IsVisible) Play(Resting); };
                button.GotKeyboardFocus += delegate { button.BorderBrush = Accent; };
                button.LostKeyboardFocus += delegate { button.BorderBrush = line; };
                grid.Children.Add(button);
            }
        }

        static void Bounce(Button button)
        {
            ScaleTransform scale = new ScaleTransform(1, 1);
            button.RenderTransformOrigin = new Point(0.5, 0.5);
            button.RenderTransform = scale;
            DoubleAnimation spring = new DoubleAnimation(0.86, 1, new Duration(TimeSpan.FromMilliseconds(420)))
            {
                EasingFunction = new ElasticEase { Oscillations = 2, Springiness = 5, EasingMode = EasingMode.EaseOut }
            };
            scale.BeginAnimation(ScaleTransform.ScaleXProperty, spring);
            scale.BeginAnimation(ScaleTransform.ScaleYProperty, spring);
        }

        // ---- Settings

        UIElement BuildSizes()
        {
            UniformGrid row = new UniformGrid { Rows = 1 };
            string[] names = { "Tí hon", "Bé", "Nhỏ", "Vừa", "Ú", "Siêu ú" };
            double[] scales = Settings.Scales;
            Button[] buttons = new Button[names.Length];
            Action<int> select = chosen =>
            {
                for (int i = 0; i < buttons.Length; i++)
                {
                    buttons[i].Background = i == chosen ? Accent : Brushes.Transparent;
                    buttons[i].Foreground = i == chosen ? OnAccent : soft;
                }
            };
            for (int i = 0; i < names.Length; i++)
            {
                int index = i;
                buttons[i] = Plain(new Button { Content = names[i], FontWeight = FontWeights.SemiBold, Height = 28, BorderThickness = new Thickness(0) }, 9);
                buttons[i].Click += delegate
                {
                    settings.Scale = scales[index];
                    overlay.SetScale(scales[index]);
                    select(index);
                };
                row.Children.Add(buttons[i]);
            }
            select(Array.IndexOf(scales, settings.Scale));
            return new Border { CornerRadius = new CornerRadius(12), Background = card, Padding = new Thickness(4), Child = row };
        }

        UIElement BuildToggles()
        {
            // Two columns, so the panel still fits on small laptop screens.
            UniformGrid rows = new UniformGrid { Columns = 2, Margin = new Thickness(-8, 0, -8, 0) };
            rows.Children.Add(ToggleRow("Nuôi thêm mèo", settings.Cat, on =>
            {
                settings.Cat = on;
                overlay.SetCat(on);
                if (!on) Choose(Species.Corgi);
                UpdateTogether();
            }));
            rows.Children.Add(ToggleRow("Đuổi theo chuột", settings.Follow, on => { settings.Follow = on; overlay.SetFollow(on); UpdateTogether(); }));
            rows.Children.Add(ToggleRow("Nói kháy", settings.Talk, on => { settings.Talk = on; overlay.SetTalk(on); }));
            rows.Children.Add(ToggleRow("Tự làm trò", settings.AutoTricks, on => { settings.AutoTricks = on; overlay.SetAutoTricks(on); }));
            rows.Children.Add(ToggleRow("Để ý thao tác", settings.React, on => { settings.React = on; overlay.SetReact(on); }));
            rows.Children.Add(ToggleRow("Mở cùng máy", settings.StartWithWindows, on => settings.StartWithWindows = on));
            return new Border { CornerRadius = new CornerRadius(12), Background = card, Padding = new Thickness(12, 0, 12, 0), Margin = new Thickness(0, 12, 0, 0), Child = rows };
        }

        /// A check box dressed up as a switch, so keyboard and screen readers keep working.
        CheckBox ToggleRow(string label, bool on, Action<bool> changed)
        {
            FrameworkElementFactory knob = new FrameworkElementFactory(typeof(Border), "knob");
            knob.SetValue(WidthProperty, 14.0);
            knob.SetValue(HeightProperty, 14.0);
            knob.SetValue(Border.CornerRadiusProperty, new CornerRadius(7));
            knob.SetValue(Border.BackgroundProperty, Brushes.White);
            knob.SetValue(MarginProperty, new Thickness(3));
            knob.SetValue(HorizontalAlignmentProperty, HorizontalAlignment.Left);
            FrameworkElementFactory track = new FrameworkElementFactory(typeof(Border), "track");
            track.SetValue(WidthProperty, 36.0);
            track.SetValue(HeightProperty, 20.0);
            track.SetValue(Border.CornerRadiusProperty, new CornerRadius(10));
            track.SetValue(Border.BackgroundProperty, soft);
            track.SetValue(DockPanel.DockProperty, Dock.Right);
            track.AppendChild(knob);
            FrameworkElementFactory text = new FrameworkElementFactory(typeof(ContentPresenter));
            text.SetValue(VerticalAlignmentProperty, VerticalAlignment.Center);
            FrameworkElementFactory row = new FrameworkElementFactory(typeof(DockPanel));
            row.SetValue(DockPanel.BackgroundProperty, Brushes.Transparent);
            row.AppendChild(track);
            row.AppendChild(text);

            ControlTemplate template = new ControlTemplate(typeof(CheckBox)) { VisualTree = row };
            Trigger isOn = new Trigger { Property = ToggleButton.IsCheckedProperty, Value = true };
            isOn.Setters.Add(new Setter(Border.BackgroundProperty, Accent, "track"));
            isOn.Setters.Add(new Setter(HorizontalAlignmentProperty, HorizontalAlignment.Right, "knob"));
            template.Triggers.Add(isOn);

            CheckBox box = new CheckBox { Content = label, IsChecked = on, Template = template, Height = 34, FontSize = 12.5, Margin = new Thickness(8, 0, 8, 0), Foreground = ink, Cursor = Cursors.Hand };
            box.Checked += delegate { changed(true); };
            box.Unchecked += delegate { changed(false); };
            return box;
        }

        // ---- Helpers

        Button LinkButton(string label, Action action)
        {
            Button button = Plain(new Button { Content = label, Foreground = soft, FontWeight = FontWeights.SemiBold, FontSize = 12,
                                               Background = Brushes.Transparent, BorderThickness = new Thickness(0), Padding = new Thickness(4, 2, 4, 2) }, 6);
            button.Click += delegate { action(); };
            return button;
        }

        /// Replaces the stock Windows button chrome with a plain rounded box.
        static Button Plain(Button button, double radius)
        {
            FrameworkElementFactory content = new FrameworkElementFactory(typeof(ContentPresenter));
            content.SetValue(HorizontalAlignmentProperty, HorizontalAlignment.Center);
            content.SetValue(VerticalAlignmentProperty, VerticalAlignment.Center);
            content.SetValue(MarginProperty, new TemplateBindingExtension(PaddingProperty));
            FrameworkElementFactory box = new FrameworkElementFactory(typeof(Border));
            box.SetValue(Border.CornerRadiusProperty, new CornerRadius(radius));
            box.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(BackgroundProperty));
            box.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(BorderBrushProperty));
            box.SetValue(Border.BorderThicknessProperty, new TemplateBindingExtension(BorderThicknessProperty));
            box.AppendChild(content);
            button.Template = new ControlTemplate(typeof(Button)) { VisualTree = box };
            button.Cursor = Cursors.Hand;
            return button;
        }

        static Color Rgb(int hex) { return Color.FromRgb((byte)(hex >> 16), (byte)(hex >> 8), (byte)hex); }

        static Brush Solid(int hex)
        {
            SolidColorBrush brush = new SolidColorBrush(Rgb(hex));
            brush.Freeze();
            return brush;
        }
    }
}
