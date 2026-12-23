using System.Globalization;
using Domain;
using Domain.Selection;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.Services.Localization;

/// <summary>Turns game facts into short sentences in the interface language.</summary>
public sealed class GameTextFormatter
{
    public const string Separator = " · ";
    private const int CardGenreLimit = 3;
    private const double DaysPerMonth = 30;
    private const double DaysPerYear = 365.25;

    private readonly ILocalizationService _localization;
    private readonly StoreVocabulary _vocabulary;

    public GameTextFormatter(ILocalizationService localization, StoreVocabulary vocabulary)
    {
        _localization = localization ?? throw new ArgumentNullException(nameof(localization));
        _vocabulary = vocabulary ?? throw new ArgumentNullException(nameof(vocabulary));
    }

    private CultureInfo Culture => CultureInfo.GetCultureInfo(_localization.CurrentLanguage);

    public string Playtime(TimeSpan playtime)
    {
        if (playtime < TimeSpan.FromHours(1))
            return _localization.GetString("Time_Minutes", Math.Max(0, (int)Math.Round(playtime.TotalMinutes)).ToString(Culture));
        return _localization.GetString("Time_Hours", playtime.TotalHours.ToString(playtime.TotalHours < 10 ? "0.#" : "N0", Culture));
    }

    /// <summary>Time that already passed, such as "5 days", "3 months" or "2 years". An incomplete unit does not count.</summary>
    public string Span(TimeSpan span) => Span(span, MidpointRounding.ToZero);

    /// <summary>Time still to come. Leaving out the incomplete unit would promise the end too early.</summary>
    public string Forecast(TimeSpan span) => Span(span, MidpointRounding.AwayFromZero);

    private string Span(TimeSpan span, MidpointRounding rounding)
    {
        var days = Math.Max(1, (int)Math.Round(span.TotalDays));
        if (days == 1) return _localization.GetString("Time_Day", 1);
        // Each unit starts at two, which also keeps the plural right.
        if (days < 2 * DaysPerMonth) return _localization.GetString("Time_Days", days);
        return days < 2 * DaysPerYear
            ? _localization.GetString("Time_Months", Math.Round(days / DaysPerMonth, rounding))
            : _localization.GetString("Time_Years", Math.Round(days / DaysPerYear, rounding).ToString("N0", Culture));
    }

    /// <summary>Compares calendar days, because a session last night happened "yesterday" even eight hours ago.</summary>
    public string Ago(DateTimeOffset moment, DateTimeOffset now)
    {
        var days = (now.Date - moment.ToOffset(now.Offset).Date).Days;
        return days switch
        {
            <= 0 => _localization.GetString("Time_Today"),
            1 => _localization.GetString("Time_Yesterday"),
            _ => _localization.GetString("Time_Ago", Span(TimeSpan.FromDays(days))),
        };
    }

    public string Size(long bytes)
    {
        var gigabytes = bytes / (1024d * 1024 * 1024);
        return gigabytes >= 1
            ? gigabytes.ToString(gigabytes < 100 ? "0.#" : "N0", Culture) + "\u00A0GB"
            : (bytes / (1024d * 1024)).ToString("N0", Culture) + "\u00A0MB";
    }

    /// <summary>In the local time zone, with day and month in the order of the interface language.</summary>
    public string DateAndTime(DateTimeOffset moment) => moment.ToLocalTime().ToString("g", Culture);

    public string Month(DateTimeOffset date) => date.UtcDateTime.ToString("MMM yyyy", Culture);

    public string Number(int value) => value.ToString("N0", Culture);

    public string Percentage(int value) => value.ToString(Culture) + "%";

    public string Percentage(double ratio)
    {
        var percentage = ratio * 100;
        return percentage switch
        {
            <= 0 => "0%",
            < 1 => "<1%",
            // Rounding 99.6% up would claim that nothing is left.
            > 99 and < 100 => "99%",
            _ => percentage.ToString("0", Culture) + "%",
        };
    }

    /// <summary>The joke about the share of the library that was never opened.</summary>
    public string Quip(double neverPlayedRatio) => _localization.GetString("Insights_Quip_" + neverPlayedRatio switch
    {
        <= 0 => "None",
        < 0.25 => "Low",
        // Half still belongs here, because the next one says "more than half".
        <= 0.5 => "Medium",
        < 0.75 => "High",
        _ => "Extreme",
    });

    /// <summary>Odds keep a decimal place, since a fair draw in a large library is well below 1%.</summary>
    public string Odds(double chance)
    {
        var percentage = chance * 100;
        if (percentage is > 0 and < 0.1) return "<" + 0.1.ToString("0.0", Culture) + "%";
        return percentage.ToString(percentage < 10 ? "0.0" : "0", Culture) + "%";
    }

    public string PlaytimeBand(PlaytimeBand band) => _localization.GetString("Playtime_" + band);

    public string? Genre(int id) => _vocabulary.GenreName(id, _localization.CurrentLanguage);

    public string? Tag(int id) => _vocabulary.TagName(id, _localization.CurrentLanguage);

    public string Genres(GameEntry game, int limit = int.MaxValue)
        => string.Join(", ", _vocabulary.GenreNames(game, _localization.CurrentLanguage).Take(limit));

    public string Reason(DrawReason reason, GameEntry game, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(reason);
        ArgumentNullException.ThrowIfNull(game);
        return reason.Kind switch
        {
            DrawReasonKind.BarelyPlayed => _localization.GetString("Reason_BarelyPlayed", Playtime(reason.Duration ?? TimeSpan.Zero)),
            DrawReasonKind.LongUntouched => _localization.GetString("Reason_LongUntouched", Span(reason.Duration ?? TimeSpan.Zero)),
            DrawReasonKind.RecentlyPlayed => _localization.GetString("Reason_RecentlyPlayed", Ago(game.LastPlayed ?? now, now)),
            DrawReasonKind.Acclaimed when reason.Score is { } share => _localization.GetString("Reason_AcclaimedShare", Percentage(share)),
            DrawReasonKind.CriticsChoice => _localization.GetString("Reason_CriticsChoice", reason.Score ?? 0),
            DrawReasonKind.WellReviewed => _localization.GetString("Reason_WellReviewed", Percentage(reason.Score ?? 0)),
            _ => _localization.GetString("Reason_" + reason.Kind),
        };
    }

    /// <summary>Playtime, last session and reviews in one line. Empty when Steam knows nothing about them.</summary>
    public string Activity(GameEntry game, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(game);
        var parts = new List<string>(3);
        if (game.PlayState == PlayState.NeverPlayed) parts.Add(_localization.GetString("Fact_NeverOpened"));
        if (game.Playtime is { } playtime && playtime > TimeSpan.Zero) parts.Add(Playtime(playtime));
        if (game.LastPlayed is { } lastPlayed) parts.Add(Ago(lastPlayed, now));
        if (game.Metadata.ReviewPercentage is { } reviews) parts.Add(_localization.GetString("Fact_ReviewsValue", Percentage(reviews)));
        return string.Join(Separator, parts);
    }

    /// <summary>Genres and studio in one line.</summary>
    public string Description(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);
        var genres = Genres(game, CardGenreLimit);
        return string.Join(Separator, new[] { genres, game.Metadata.Developer }.Where(part => !string.IsNullOrWhiteSpace(part)));
    }
}
