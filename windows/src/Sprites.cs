// C# 5 only: the installer compiles these files with the csc.exe that ships inside Windows.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

namespace CorgiCursor
{
    /// Sheet names are the lower-camel file names in the sprites folder.
    enum Anim
    {
        Idle, Walk, Run, Sit, Sleep, PawL, PawR,
        Twerk, Roll, Tumble, Shock, Dance, Scoot, Sneeze, Balloon, Howl, Dizzy, Dead, Eat, Love, Held, Angry, Box,
        Crawl, Stretch, Yawn, Groom, Lounge, Dig, Beg
    }

    enum Species { Corgi, Cat }

    /// Same numbers as Anim in SetNhi/PetSprites.swift.
    static class AnimInfo
    {
        public static int Frames(Anim a)
        {
            switch (a)
            {
                case Anim.Sleep: case Anim.PawL: case Anim.PawR: return 8;
                case Anim.Twerk: case Anim.Roll: case Anim.Tumble: case Anim.Dance:
                case Anim.Sneeze: case Anim.Howl: case Anim.Dizzy: case Anim.Stretch: return 16;
                case Anim.Dead: return 20;
                case Anim.Balloon: return 24;
                default: return 12;
            }
        }

        public static double Fps(Anim a)
        {
            switch (a)
            {
                case Anim.Idle: case Anim.Sit: return 9;
                case Anim.Sleep: return 4;
                case Anim.Walk: return 19;
                case Anim.Run: return 27;
                case Anim.Twerk: return 30;
                case Anim.Dance: return 22;
                case Anim.PawL: case Anim.PawR: case Anim.Dizzy:
                case Anim.Roll: case Anim.Tumble: case Anim.Shock: return 15;
                case Anim.Dead: case Anim.Balloon: case Anim.Held: return 12;
                case Anim.Angry: case Anim.Dig: return 14;
                case Anim.Stretch: case Anim.Beg: return 10;
                case Anim.Yawn: return 7;
                case Anim.Groom: return 11;
                case Anim.Lounge: return 6;
                case Anim.Box: return 24;
                default: return 13;
            }
        }

        public static bool IsDirectional(Anim a) { return a <= Anim.PawR || a == Anim.Crawl; }
        public static int Rows(Anim a) { return IsDirectional(a) ? 9 : 1; }

        public static string FileName(Species species, Anim a)
        {
            string s = a.ToString();
            return (species == Species.Cat ? "cat_" : "") + char.ToLowerInvariant(s[0]) + s.Substring(1) + ".png";
        }
    }

    /// Decoded sheets for the overlay thread. The everyday ones stay loaded, tricks come and go.
    sealed class SpriteStore : IDisposable
    {
        public const int CellPoints = 120;
        public const double GroundFraction = 0.20;
        const int MaxTrickSheets = 3;

        public static readonly string Folder = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "sprites");

        readonly Species species;
        readonly Dictionary<Anim, Bitmap> sheets = new Dictionary<Anim, Bitmap>();
        readonly List<Anim> recent = new List<Anim>();
        public readonly Bitmap Fx = Load("fx.png");

        public SpriteStore(Species species) { this.species = species; }

        public Bitmap Sheet(Anim anim)
        {
            Bitmap sheet;
            if (!sheets.TryGetValue(anim, out sheet))
            {
                sheet = Load(AnimInfo.FileName(species, anim));
                sheets[anim] = sheet;
            }
            if (anim > Anim.Sit)
            {
                recent.Remove(anim);
                recent.Add(anim);
                if (recent.Count > MaxTrickSheets)
                {
                    sheets[recent[0]].Dispose();
                    sheets.Remove(recent[0]);
                    recent.RemoveAt(0);
                }
            }
            return sheet;
        }

        /// Premultiplied copy, which GDI+ blends fastest, and which does not lock the file.
        static Bitmap Load(string name)
        {
            using (Image file = Image.FromFile(Path.Combine(Folder, name)))
            {
                Bitmap copy = new Bitmap(file.Width, file.Height, PixelFormat.Format32bppPArgb);
                using (Graphics g = Graphics.FromImage(copy))
                {
                    g.CompositingMode = CompositingMode.SourceCopy;
                    g.DrawImage(file, new Rectangle(0, 0, file.Width, file.Height), 0, 0, file.Width, file.Height, GraphicsUnit.Pixel);
                }
                return copy;
            }
        }

        public void Dispose()
        {
            foreach (Bitmap b in sheets.Values) b.Dispose();
            Fx.Dispose();
        }
    }
}
