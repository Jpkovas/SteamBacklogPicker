using Domain;
using Domain.Insights;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>A headline number.</summary>
public sealed record InsightTile(string Label, string Value)
{
    public override string ToString() => $"{Label}: {Value}";
}

/// <summary>One bar of a ranking. Opening it shows the same games in the library.</summary>
/// <param name="Fraction">Length relative to the largest bar of the group, from 0 to 1.</param>
/// <param name="Detail">The whole story in a sentence, used by tooltips and screen readers.</param>
public sealed record InsightBar(string Label, string Value, double Fraction, string Detail, PlaytimeBand? Band = null, StoreTerm Term = default)
{
    private const double SmallestVisibleWidth = 2;

    /// <summary>Width of a bar in the space its shell reserves for it. A count above zero is never invisible.</summary>
    public static double WidthWithin(double available, double fraction)
        => fraction <= 0 || available <= 0 ? 0 : Math.Max(SmallestVisibleWidth, available * Math.Min(1, fraction));

    public override string ToString() => Detail;
}

/// <summary>A game highlighted by the report.</summary>
public sealed record InsightGame(GameEntry Entry, string Value)
{
    public string Title => Entry.Title;

    public override string ToString() => $"{Title}: {Value}";
}

/// <summary>The report about the library, ready to be shown. It is replaced as a whole, never edited.</summary>
public sealed class InsightsViewModel
{
    private const double LowRatio = 0.25;
    private const double HighRatio = 0.5;
    private const double ExtremeRatio = 0.75;

    private readonly BacklogInsights _insights;
    private readonly ILocalizationService _localization;
    private readonly GameTextFormatter _text;

    internal InsightsViewModel(BacklogInsights insights, int recentDraws, int playedDraws, ILocalizationService localization, GameTextFormatter text)
    {
        _insights = insights;
        _localization = localization;
        _text = text;

        Headline = _text.Percentage(insights.NeverPlayedRatio);
        Quip = localization.GetString("Insights_Quip_" + QuipLevel(insights.NeverPlayedRatio));
        Tiles = new[]
        {
            Tile("Insights_Games", _text.Number(insights.TotalGames)),
            Tile("Insights_NeverOpened", _text.Number(insights.NeverPlayed)),
            Tile("Insights_Playtime", _text.Playtime(insights.TotalPlaytime)),
            Tile("Insights_Recent", _text.Playtime(insights.RecentPlaytime)),
        };
        PlaytimeBars = CreatePlaytimeBars();
        GenreBars = CreateGenreBars();
        MostPlayed = insights.MostPlayed.Select(game => new InsightGame(game, _text.Playtime(game.Playtime ?? TimeSpan.Zero))).ToArray();
        ForgottenGems = insights.ForgottenGems.Select(game => new InsightGame(game, Praise(game))).ToArray();
        IdleGames = insights.LargestIdleGames.Select(game => new InsightGame(game, _text.Size(game.SizeOnDisk ?? 0))).ToArray();
        MostPlayedHelp = MostPlayed.Count == 0
            ? localization.GetString("Insights_MostPlayedEmpty")
            : localization.GetString("Insights_MostPlayedHelp", _text.Percentage(insights.MostPlayedShare));
        ForgottenGemsHelp = localization.GetString(ForgottenGems.Count == 0 ? "Insights_GemsEmpty" : "Insights_GemsHelp");
        IdleHelp = insights.IdleInstallations.Games == 0
            ? localization.GetString("Insights_IdleEmpty")
            : localization.GetString("Insights_IdleHelp", localization.FormatGameCount(insights.IdleInstallations.Games), _text.Size(insights.IdleInstallations.Bytes));
        Projection = DescribeProjection();
        FollowThrough = recentDraws == 0
            ? localization.GetString("Insights_FollowEmpty")
            : localization.GetString("Insights_Follow", _text.Number(playedDraws), _text.Number(recentDraws));
        var untracked = insights.TotalGames - insights.TrackedGames;
        Untracked = untracked == 0 ? string.Empty : localization.GetString("Insights_Untracked", localization.FormatGameCount(untracked));
    }

    /// <summary>False when Steam has no activity on record, which makes every percentage meaningless.</summary>
    public bool HasActivityData => _insights.HasActivityData;

    /// <summary>Share of the library that was never opened.</summary>
    public string Headline { get; }

    public string Quip { get; }

    public IReadOnlyList<InsightTile> Tiles { get; }

    public IReadOnlyList<InsightBar> PlaytimeBars { get; }

    public IReadOnlyList<InsightBar> GenreBars { get; }

    public bool HasGenres => GenreBars.Count > 0;

    public IReadOnlyList<InsightGame> MostPlayed { get; }

    public string MostPlayedHelp { get; }

    public IReadOnlyList<InsightGame> ForgottenGems { get; }

    public string ForgottenGemsHelp { get; }

    public IReadOnlyList<InsightGame> IdleGames { get; }

    public string IdleHelp { get; }

    public string Projection { get; }

    /// <summary>How many of the drawn games were actually played afterwards.</summary>
    public string FollowThrough { get; }

    public string Untracked { get; }

    public bool HasUntracked => Untracked.Length > 0;

    private InsightTile Tile(string key, string value) => new(_localization.GetString(key), value);

    private static string QuipLevel(double ratio) => ratio switch
    {
        <= 0 => "None",
        < LowRatio => "Low",
        < HighRatio => "Medium",
        < ExtremeRatio => "High",
        _ => "Extreme",
    };

    private IReadOnlyList<InsightBar> CreatePlaytimeBars()
    {
        var largest = _insights.PlaytimeBands.Select(band => band.Count).DefaultIfEmpty().Max();
        var total = _insights.PlaytimeBands.Sum(band => band.Count);
        return _insights.PlaytimeBands.Select(band =>
        {
            var label = _text.PlaytimeBand(band.Band);
            var share = total == 0 ? 0 : (double)band.Count / total;
            return new InsightBar(label, _text.Number(band.Count), Fraction(band.Count, largest),
                _localization.GetString("Insights_BandDetail", label, _localization.FormatGameCount(band.Count), _text.Percentage(share)),
                Band: band.Band);
        }).ToArray();
    }

    private IReadOnlyList<InsightBar> CreateGenreBars()
    {
        var largest = _insights.Genres.Select(genre => genre.Games).DefaultIfEmpty().Max();
        return _insights.Genres
            .Select(genre => (Genre: genre, Label: _text.Genre(genre.GenreId)))
            .Where(entry => entry.Label is not null)
            .Select(entry => new InsightBar(entry.Label!, _text.Number(entry.Genre.Games), Fraction(entry.Genre.Games, largest),
                _localization.GetString("Insights_GenreDetail", entry.Label!, _localization.FormatGameCount(entry.Genre.Games),
                    _text.Number(entry.Genre.NeverPlayed), _text.Playtime(entry.Genre.Playtime)),
                Term: StoreTerm.Genre(entry.Genre.GenreId)))
            .ToArray();
    }

    private static double Fraction(int value, int largest) => largest == 0 ? 0 : (double)value / largest;

    private string Praise(GameEntry game) => game.Metadata.ReviewPercentage is { } reviews
        ? _text.Percentage(reviews)
        : game.Metadata.MetacriticScore is { } score ? _text.Number(score) : string.Empty;

    private string DescribeProjection()
    {
        if (_insights.Projection is not { } projection) return _localization.GetString("Insights_ProjectionDone");
        var pile = _localization.FormatGameCount(projection.Games);
        return projection.Duration is { } duration
            ? _localization.GetString("Insights_Projection", pile, _text.Playtime(projection.AssumedPlaytimePerGame), _text.Playtime(projection.RecentPlaytime), _text.Span(duration))
            : _localization.GetString("Insights_ProjectionNever", pile);
    }
}
