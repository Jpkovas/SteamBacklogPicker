namespace Domain;

/// <summary>Playtime ranges shared by the library filter and the backlog report.</summary>
public enum PlaytimeBand
{
    NeverPlayed = 0,
    UnderOneHour = 1,
    OneToFiveHours = 2,
    FiveToTwentyHours = 3,
    TwentyToHundredHours = 4,
    OverHundredHours = 5,
}

public static class PlaytimeBands
{
    public static IReadOnlyList<PlaytimeBand> All { get; } = Enum.GetValues<PlaytimeBand>();

    /// <summary>Returns null when the playtime is not known; a guess here would inflate the "never opened" pile.</summary>
    public static PlaytimeBand? Of(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);
        return game.PlayState switch
        {
            PlayState.NeverPlayed => PlaytimeBand.NeverPlayed,
            // Opened at some point, but Steam recorded no minutes for it.
            PlayState.Played when game.Playtime is null => null,
            PlayState.Played => Of(game.Playtime!.Value),
            _ => null,
        };
    }

    private static PlaytimeBand Of(TimeSpan playtime) => playtime.TotalHours switch
    {
        < 1 => PlaytimeBand.UnderOneHour,
        < 5 => PlaytimeBand.OneToFiveHours,
        < 20 => PlaytimeBand.FiveToTwentyHours,
        < 100 => PlaytimeBand.TwentyToHundredHours,
        _ => PlaytimeBand.OverHundredHours,
    };
}
