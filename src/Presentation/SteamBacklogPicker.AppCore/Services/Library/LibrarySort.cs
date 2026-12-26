using Domain;

namespace SteamBacklogPicker.UI.Services.Library;

public enum LibrarySort
{
    Title = 0,
    MostPlayed = 1,
    LeastPlayed = 2,
    RecentlyPlayed = 3,
    LongestUntouched = 4,
    BestReviewed = 5,
    NewestRelease = 6,
    LargestInstall = 7,
}

public static class LibrarySorter
{
    /// <summary>Games without the sorted value always go last, whatever the direction. The title breaks every tie.</summary>
    public static IReadOnlyList<GameEntry> Sort(IReadOnlyList<GameEntry> games, LibrarySort sort)
    {
        ArgumentNullException.ThrowIfNull(games);
        return sort switch
        {
            LibrarySort.MostPlayed => Descending(games, game => game.Playtime?.Ticks),
            LibrarySort.LeastPlayed => Ascending(games, game => game.Playtime?.Ticks),
            LibrarySort.RecentlyPlayed => Descending(games, game => game.LastPlayed?.UtcTicks),
            LibrarySort.LongestUntouched => Ascending(games, game => game.LastPlayed?.UtcTicks),
            LibrarySort.BestReviewed => games
                .OrderByDescending(game => game.Metadata.ReviewScore ?? -1)
                .ThenByDescending(game => game.Metadata.ReviewPercentage ?? -1)
                .ThenBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase)
                .ToArray(),
            LibrarySort.NewestRelease => Descending(games, game => game.Metadata.ReleaseDate?.UtcTicks),
            LibrarySort.LargestInstall => Descending(games, game => game.SizeOnDisk is > 0 ? game.SizeOnDisk : null),
            _ => games.OrderBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase).ToArray(),
        };
    }

    private static GameEntry[] Descending(IReadOnlyList<GameEntry> games, Func<GameEntry, long?> value)
        => games
            .OrderByDescending(game => value(game) ?? long.MinValue)
            .ThenBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();

    private static GameEntry[] Ascending(IReadOnlyList<GameEntry> games, Func<GameEntry, long?> value)
        => games
            .OrderBy(game => value(game) ?? long.MaxValue)
            .ThenBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase)
            .ToArray();
}
