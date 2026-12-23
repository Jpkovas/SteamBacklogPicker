namespace Domain;

public enum PlayState
{
    /// <summary>Steam has no activity record for the current account.</summary>
    Unknown = 0,
    NeverPlayed = 1,
    Played = 2,
}
