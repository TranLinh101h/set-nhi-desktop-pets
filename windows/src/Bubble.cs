using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;

namespace CorgiCursor
{
    /// Comic-style speech bubble, drawn with GDI+ in the same brown-outline look as the sprites.
    sealed class Bubble : IDisposable
    {
        const float Tail = 9;
        static readonly Color Paper = Color.FromArgb(255, 251, 242), Outline = Color.FromArgb(92, 48, 31), Ink = Color.FromArgb(74, 41, 26);

        readonly Font font = new Font("Segoe UI", 13, FontStyle.Bold, GraphicsUnit.Pixel);
        readonly StringFormat format = new StringFormat(StringFormat.GenericTypographic) { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        string text;
        double age, life;
        SizeF size; // including the tail, before dpi

        public bool IsVisible { get { return text != null; } }

        public void Show(string line, Graphics measure)
        {
            SizeF s = measure.MeasureString(line, font, new SizeF(196, 60), format);
            size = new SizeF(Math.Max(46, (float)Math.Ceiling(s.Width) + 32), (float)Math.Ceiling(s.Height) + 14 + Tail);
            text = line;
            age = 0;
            life = 1.6 + 0.045 * line.Length;
        }

        public void Hide() { text = null; }

        public void Tick(double dt)
        {
            if (text == null) return;
            age += dt;
            if (age >= life) text = null;
        }

        /// tipAbove / tipBelow: where the tail points in the window; feet and area are in screen pixels.
        public void Draw(Graphics g, PointF tipAbove, PointF tipBelow, PointF feet, Rectangle area, float dpi)
        {
            if (text == null) return;
            float half = (size.Width / 2 + 6) * dpi;
            float shift = (Math.Max(0, area.Left + half - feet.X) - Math.Max(0, feet.X + half - area.Right)) / dpi;
            bool below = feet.Y - (tipBelow.Y - tipAbove.Y) - (size.Height + 4) * dpi < area.Top;
            PointF tip = below ? tipBelow : tipAbove;

            double t = Math.Min(age / 0.28, 1) - 1;
            float pop = (float)(0.2 + 0.8 * (1 + 2.70158 * t * t * t + 1.70158 * t * t)) * dpi;
            if (life - age < 0.12) pop *= (float)Math.Max(0.01, (life - age) / 0.12);

            GraphicsState state = g.Save();
            g.TranslateTransform(tip.X, tip.Y);
            g.ScaleTransform(pop, pop);
            float r = 13, w = size.Width, h = size.Height - Tail;
            RectangleF body = new RectangleF(-w / 2 + shift, below ? Tail : -size.Height, w, h);
            // Keep the tail on the straight part of the edge.
            float limit = w / 2 - r - 7, foot = shift + Math.Min(Math.Max(-shift, -limit), limit);
            using (GraphicsPath path = new GraphicsPath())
            {
                float d = r * 2;
                path.AddArc(body.Left, body.Top, d, d, 180, 90);
                if (below) path.AddLines(new[] { new PointF(foot - 7, body.Top), new PointF(foot - 1, 0), new PointF(foot + 7, body.Top) });
                path.AddArc(body.Right - d, body.Top, d, d, 270, 90);
                path.AddArc(body.Right - d, body.Bottom - d, d, d, 0, 90);
                if (!below) path.AddLines(new[] { new PointF(foot + 7, body.Bottom), new PointF(foot - 1, 0), new PointF(foot - 7, body.Bottom) });
                path.AddArc(body.Left, body.Bottom - d, d, d, 90, 90);
                path.CloseFigure();

                for (int i = 3; i >= 1; i--) // soft shadow
                    using (Pen shadow = new Pen(Color.FromArgb(16, 64, 30, 12), 2 + i * 2.4f) { LineJoin = LineJoin.Round })
                    {
                        g.TranslateTransform(0, 1.6f);
                        g.DrawPath(shadow, path);
                        g.TranslateTransform(0, -1.6f);
                    }
                using (Brush paper = new SolidBrush(Paper)) g.FillPath(paper, path);
                using (Pen pen = new Pen(Outline, 2) { LineJoin = LineJoin.Round }) g.DrawPath(pen, path);
            }
            g.TextRenderingHint = TextRenderingHint.AntiAlias; // ClearType needs an opaque background
            using (Brush ink = new SolidBrush(Ink)) g.DrawString(text, font, ink, RectangleF.Inflate(body, -6, -4), format);
            g.Restore(state);
        }

        public void Dispose()
        {
            font.Dispose();
            format.Dispose();
        }
    }
}
