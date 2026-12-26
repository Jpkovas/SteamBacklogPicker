using Domain.Selection;

namespace Domain.Insights;

public static class BacklogAnalyzer
{
    public const int HighlightLimit = 5;
    public const int GenreLimit = 8;

    /// <summary>Steam does not publish how long a game takes, so the projection states its own assumption.</summary>
    public static readonly TimeSpan AssumedPlaytimePerGame = TimeSpan.FromHours(10);

    private static readonly TimeSpan RecentWindow = TimeSpan.FromDays(14);

    /// <param name="library">Every known entry. Soundtracks, tools and other non-games are ignored.</param>
    /// <param name="isSettled">Games the player already finished or hid. They count as history, not as pending backlog.</param>
    public static BacklogInsights Analyze(IEnumerable<GameEntry> library, Func<GameEntry, bool>? isSettled = null)
    {
        ArgumentNullException.ThrowIfNull(library);
        var games = library
            .Where(game => SelectionFilters.NormalizeCategory(game.ProductCategory) == ProductCategory.Game)
            .ToArray();
        if (games.Length == 0) return BacklogInsights.Empty;

        var neverPlayed = games.Where(game => game.PlayState == PlayState.NeverPlayed).ToArray();
        var played = games.Count(game => game.PlayState == PlayState.Played);
        var pending = neverPlayed.Where(game => isSettled?.Invoke(game) != true).ToArray();
        var idle = neverPlayed.Where(game => game.InstallState == InstallState.Installed).ToArray();
        var recentPlaytime = Sum(games, game => game.RecentPlaytime);

        return new BacklogInsights
        {
            TotalGames = games.Length,
            TrackedGames = neverPlayed.Length + played,
            NeverPlayed = neverPlayed.Length,
            Played = played,
            TotalPlaytime = Sum(games, game => game.Playtime),
            RecentPlaytime = recentPlaytime,
            PlaytimeBands = CountBands(games),
            Genres = SummarizeGenres(games),
            MostPlayed = games
                .Where(game => game.Playtime > TimeSpan.Zero)
                .OrderByDescending(game => game.Playtime)
                .ThenBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase)
                .Take(HighlightLimit)
                .ToArray(),
            ForgottenGems = games
                .Where(game => IsForgottenGem(game) && isSettled?.Invoke(game) != true)
                .OrderByDescending(game => game.Metadata.ReviewScore ?? 0)
                .ThenByDescending(game => game.Metadata.ReviewPercentage ?? game.Metadata.MetacriticScore ?? 0)
                .ThenBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase)
                .Take(HighlightLimit)
                .ToArray(),
            LargestIdleGames = idle
                .Where(game => game.SizeOnDisk > 0)
                .OrderByDescending(game => game.SizeOnDisk)
                .Take(HighlightLimit)
                .ToArray(),
            IdleInstallations = new IdleInstallations(idle.Length, idle.Sum(game => Math.Max(0L, game.SizeOnDisk ?? 0L))),
            Projection = pending.Length == 0 ? null : Project(pending.Length, recentPlaytime),
        };
    }

    private static bool IsForgottenGem(GameEntry game)
        => DrawPlanner.IsAcclaimed(game)
            && Domain.PlaytimeBands.Of(game) is PlaytimeBand.NeverPlayed or PlaytimeBand.UnderOneHour;

    private static BacklogProjection Project(int games, TimeSpan recentPlaytime)
    {
        TimeSpan? duration = null;
        if (recentPlaytime > TimeSpan.Zero)
        {
            var windows = games * AssumedPlaytimePerGame.TotalMinutes / recentPlaytime.TotalMinutes;
            var days = windows * RecentWindow.TotalDays;
            // A single minute in two weeks turns a large library into geological time. Keep the value representable.
            duration = TimeSpan.FromDays(Math.Min(days, TimeSpan.FromDays(365_000).TotalDays));
        }

        return new BacklogProjection(games, AssumedPlaytimePerGame, recentPlaytime, duration);
    }

    private static IReadOnlyList<PlaytimeBandCount> CountBands(IReadOnlyList<GameEntry> games)
    {
        var counts = games
            .Select(Domain.PlaytimeBands.Of)
            .Where(band => band is not null)
            .GroupBy(band => band!.Value)
            .ToDictionary(group => group.Key, group => group.Count());
        return Domain.PlaytimeBands.All
            .Select(band => new PlaytimeBandCount(band, counts.GetValueOrDefault(band)))
            .ToArray();
    }

    private static IReadOnlyList<GenreInsight> SummarizeGenres(IReadOnlyList<GameEntry> games)
        => games
            .SelectMany(game => game.Metadata.GenreIds.Distinct().Select(genre => (Genre: genre, Game: game)))
            .GroupBy(entry => entry.Genre)
            .Select(group => new GenreInsight(
                group.Key,
                group.Count(),
                group.Count(entry => entry.Game.PlayState == PlayState.NeverPlayed),
                Sum(group.Select(entry => entry.Game), game => game.Playtime)))
            .OrderByDescending(genre => genre.Games)
            .ThenBy(genre => genre.GenreId)
            .Take(GenreLimit)
            .ToArray();

    private static TimeSpan Sum(IEnumerable<GameEntry> games, Func<GameEntry, TimeSpan?> selector)
        => TimeSpan.FromMinutes(games.Sum(game => Math.Max(0d, (selector(game) ?? TimeSpan.Zero).TotalMinutes)));
}
