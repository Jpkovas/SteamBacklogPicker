namespace Domain.Insights;

public sealed record class PlaytimeBandCount(PlaytimeBand Band, int Count);

public sealed record class GenreInsight(int GenreId, int Games, int NeverPlayed, TimeSpan Playtime);

/// <summary>Disk space held by installed games that were never opened.</summary>
public sealed record class IdleInstallations(int Games, long Bytes);

/// <summary>
/// How long the untouched pile would last. <see cref="Duration"/> is null when nothing was played lately,
/// because dividing by zero is technically "forever".
/// </summary>
public sealed record class BacklogProjection(
    int Games,
    TimeSpan AssumedPlaytimePerGame,
    TimeSpan RecentPlaytime,
    TimeSpan? Duration);

/// <summary>A report about the whole library. It ignores filters on purpose: a mirror should not flatter.</summary>
public sealed record class BacklogInsights
{
    public static BacklogInsights Empty { get; } = new();

    public int TotalGames { get; init; }

    /// <summary>Games with an activity record. The remaining ones stay out of every percentage.</summary>
    public int TrackedGames { get; init; }

    public int NeverPlayed { get; init; }

    public int Played { get; init; }

    public TimeSpan TotalPlaytime { get; init; }

    public TimeSpan RecentPlaytime { get; init; }

    public IReadOnlyList<PlaytimeBandCount> PlaytimeBands { get; init; } = Array.Empty<PlaytimeBandCount>();

    public IReadOnlyList<GenreInsight> Genres { get; init; } = Array.Empty<GenreInsight>();

    public IReadOnlyList<GameEntry> MostPlayed { get; init; } = Array.Empty<GameEntry>();

    /// <summary>Acclaimed games that were never opened or barely touched.</summary>
    public IReadOnlyList<GameEntry> ForgottenGems { get; init; } = Array.Empty<GameEntry>();

    /// <summary>Installed games that were never opened, largest first.</summary>
    public IReadOnlyList<GameEntry> LargestIdleGames { get; init; } = Array.Empty<GameEntry>();

    public IdleInstallations IdleInstallations { get; init; } = new(0, 0);

    public BacklogProjection? Projection { get; init; }

    public bool HasActivityData => TrackedGames > 0;

    /// <summary>Share of tracked games that were never opened, from 0 to 1.</summary>
    public double NeverPlayedRatio => TrackedGames == 0 ? 0d : (double)NeverPlayed / TrackedGames;

    /// <summary>Share of the lifetime playtime taken by the most played games, from 0 to 1.</summary>
    public double MostPlayedShare => TotalPlaytime <= TimeSpan.Zero
        ? 0d
        : MostPlayed.Sum(game => (game.Playtime ?? TimeSpan.Zero).TotalMinutes) / TotalPlaytime.TotalMinutes;
}
