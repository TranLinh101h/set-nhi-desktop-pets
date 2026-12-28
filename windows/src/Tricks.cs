namespace CorgiCursor
{
    enum Trick
    {
        None,
        Twerk, Dance, Howl, Moonwalk, Zoomies,
        TailChase, Balloon, PlayDead, Scoot, Sneeze,
        Fart, Roll, Tumble, Eat, Sleep,
        // Reactions, not offered in the control panel.
        PawL, PawR, Love, Dizzy, Poke, Thrown, Act,
        // Everyday life, chosen by Mind.
        Stretch, Yawn, Groom, Lounge, Dig, Beg, Sulk, Leap, Fall
    }

    sealed class TrickItem
    {
        public readonly Trick Trick;
        public readonly string Title;
        public readonly Anim Anim;
        public readonly int Row;
        public TrickItem(Trick trick, string title, Anim anim, int row) { Trick = trick; Title = title; Anim = anim; Row = row; }
    }

    static class Tricks
    {
        /// Same order as the stills in thumbs.png (THUMBS in tools/pets_render.c).
        public static readonly TrickItem[] Menu =
        {
            new TrickItem(Trick.Dance, "Quẩy", Anim.Dance, 0),
            new TrickItem(Trick.Twerk, "Lắc mông", Anim.Twerk, 0),
            new TrickItem(Trick.Howl, "Karaoke", Anim.Howl, 0),
            new TrickItem(Trick.Moonwalk, "Moonwalk", Anim.Walk, 4),
            new TrickItem(Trick.Zoomies, "Chạy loạn", Anim.Run, 2),
            new TrickItem(Trick.TailChase, "Đuổi đuôi", Anim.Run, 6),
            new TrickItem(Trick.Balloon, "Bơm hơi", Anim.Balloon, 0),
            new TrickItem(Trick.PlayDead, "Giả chết", Anim.Dead, 0),
            new TrickItem(Trick.Scoot, "Lết mông", Anim.Scoot, 0),
            new TrickItem(Trick.Sneeze, "Hắt xì", Anim.Sneeze, 0),
            new TrickItem(Trick.Fart, "Xì hơi", Anim.Shock, 0),
            new TrickItem(Trick.Roll, "Ăn vạ", Anim.Roll, 0),
            new TrickItem(Trick.Tumble, "Lộn nhào", Anim.Tumble, 0),
            new TrickItem(Trick.Eat, "Cho ăn", Anim.Eat, 0),
            new TrickItem(Trick.Sleep, "Đi ngủ", Anim.Sleep, 2)
        };
    }
}
