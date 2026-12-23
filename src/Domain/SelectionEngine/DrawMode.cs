namespace Domain.Selection;

/// <summary>What the player wants from a draw. The library filters still apply before the mode.</summary>
public enum DrawMode
{
    /// <summary>Every eligible game has the same chance.</summary>
    Surprise = 0,

    /// <summary>Every eligible game can win, but intent, reviews and playtime change the odds.</summary>
    Curated = 1,

    NeverPlayed = 2,

    /// <summary>Barely played and untouched for months.</summary>
    SecondChance = 3,

    /// <summary>Games already in progress.</summary>
    Continue = 4,

    Acclaimed = 5,

    /// <summary>Genres that usually fit a short session.</summary>
    QuickSession = 6,
}
