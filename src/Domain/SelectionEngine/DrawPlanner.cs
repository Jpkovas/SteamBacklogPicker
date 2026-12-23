namespace Domain.Selection;

/// <summary>An eligible game plus what the player said about it.</summary>
public readonly record struct DrawCandidate(GameEntry Game, bool WantToPlay = false, bool Playing = false);

public enum DrawReasonKind
{
    WantToPlay = 0,
    Playing = 1,
    NeverPlayed = 2,
    BarelyPlayed = 3,
    LongUntouched = 4,
    RecentlyPlayed = 5,
    Acclaimed = 6,
    WellReviewed = 7,
    QuickSession = 8,
    /// <summary>Acclaimed by the press rather than by the players.</summary>
    CriticsChoice = 9,
}

/// <summary>A fact that explains a pick. The presentation layer turns it into words.</summary>
/// <param name="Score">Share of positive reviews, or the Metacritic score for <see cref="DrawReasonKind.CriticsChoice"/>.</param>
public sealed record class DrawReason(DrawReasonKind Kind, int? Score = null, TimeSpan? Duration = null);

/// <summary>
/// Decides who enters a draw, how much each game weighs and why it makes sense.
/// Everything here is deterministic; the randomness stays in the selection engine.
/// </summary>
public static class DrawPlanner
{
    public const int AcclaimedReviewPercentage = 90;
    public const int AcclaimedMetacriticScore = 85;
    public const int WellReviewedPercentage = 80;

    // Steam only grants 8 ("very positive") or more when there are enough reviews to back the percentage.
    private const int VeryPositiveReviewScore = 8;
    private const int OverwhelminglyPositiveReviewScore = 9;
    private const int RelevantTagCount = 6;
    private const int CasualGenreId = 4;
    private const int RacingGenreId = 9;
    private const int SportsGenreId = 18;

    public static readonly TimeSpan BarelyPlayedLimit = TimeSpan.FromHours(2);
    public static readonly TimeSpan SecondChanceLimit = TimeSpan.FromHours(5);
    public static readonly TimeSpan UntouchedAfter = TimeSpan.FromDays(90);
    public static readonly TimeSpan InProgressWindow = TimeSpan.FromDays(30);

    // Steam community tags. Only the most relevant tags of each game are considered.
    private static readonly HashSet<int> QuickSessionTags = new()
    {
        1773,    // Arcade
        1716,    // Roguelike
        3959,    // Roguelite
        42804,   // Action Roguelike
        1091588, // Roguelike Deckbuilder
        723991,  // Bullet Heaven
        4885,    // Bullet Hell
        4255,    // Shoot 'Em Up
        1664,    // Puzzle
        1665,    // Match 3
        1752,    // Rhythm
        1743,    // Fighting
        4158,    // Beat 'em up
        1666,    // Card Game
        791774,  // Card Battler
        5154,    // Score Attack
        8093,    // Minigames
        7178,    // Party Game
        6621,    // Pinball
        13070,   // Solitaire
        22955,   // Mini Golf
        10437,   // Trivia
        24003,   // Word Game
        1770,    // Board Game
    };

    private static readonly HashSet<int> LongCommitmentTags = new()
    {
        122,     // RPG
        4231,    // Action RPG
        4434,    // JRPG
        4474,    // CRPG
        17305,   // Strategy RPG
        21725,   // Tactical RPG
        10695,   // Party-Based RPG
        1754,    // MMORPG
        1670,    // 4X
        4364,    // Grand Strategy
        1695,    // Open World
        1100689, // Open World Survival Craft
        220585,  // Colony Sim
        4328,    // City Builder
        3799,    // Visual Novel
    };

    public static bool Matches(DrawMode mode, DrawCandidate candidate, DateTimeOffset now)
    {
        var game = candidate.Game ?? throw new ArgumentException("A candidate needs a game.", nameof(candidate));
        return mode switch
        {
            DrawMode.NeverPlayed => game.PlayState == PlayState.NeverPlayed,
            DrawMode.SecondChance => IsSecondChance(candidate, now),
            DrawMode.Continue => IsInProgress(candidate, now),
            DrawMode.Acclaimed => IsAcclaimed(game),
            DrawMode.QuickSession => FitsQuickSession(game),
            _ => true,
        };
    }

    /// <summary>Only the curated mode changes the odds. Every other mode is a fair draw among its own candidates.</summary>
    public static double Weight(DrawMode mode, DrawCandidate candidate, DateTimeOffset now)
        => mode == DrawMode.Curated ? Affinity(candidate, now) : 1d;

    /// <summary>How well a game fits the player right now. 1 is neutral.</summary>
    public static double Affinity(DrawCandidate candidate, DateTimeOffset now)
    {
        var game = candidate.Game ?? throw new ArgumentException("A candidate needs a game.", nameof(candidate));
        var weight = 1d;
        if (candidate.WantToPlay) weight *= 2.5;
        else if (candidate.Playing) weight *= 1.5;

        weight *= PlaytimeBands.Of(game) switch
        {
            PlaytimeBand.NeverPlayed => 1.5,
            PlaytimeBand.UnderOneHour => 1.35,
            PlaytimeBand.OneToFiveHours => 1.1,
            PlaytimeBand.TwentyToHundredHours => 0.7,
            PlaytimeBand.OverHundredHours => 0.45,
            _ => 1d,
        };

        weight *= game.Metadata.ReviewPercentage switch
        {
            null => 1d,
            >= 95 => 1.5,
            >= AcclaimedReviewPercentage => 1.35,
            >= WellReviewedPercentage => 1.15,
            >= 70 => 1d,
            >= 50 => 0.75,
            _ => 0.45,
        };

        // Suggesting what was on screen yesterday is not much of a suggestion.
        if (!candidate.Playing && game.LastPlayed is { } lastPlayed && now - lastPlayed < TimeSpan.FromDays(14)) weight *= 0.6;
        if (game.InstallState == InstallState.Installed) weight *= 1.15;
        return weight;
    }

    /// <summary>Facts that support a pick, strongest first. An empty list is an honest answer.</summary>
    public static IReadOnlyList<DrawReason> Explain(DrawCandidate candidate, DateTimeOffset now)
    {
        var game = candidate.Game ?? throw new ArgumentException("A candidate needs a game.", nameof(candidate));
        var reasons = new List<DrawReason>(5);
        if (candidate.WantToPlay) reasons.Add(new DrawReason(DrawReasonKind.WantToPlay));
        if (candidate.Playing) reasons.Add(new DrawReason(DrawReasonKind.Playing));

        if (game.PlayState == PlayState.NeverPlayed)
        {
            reasons.Add(new DrawReason(DrawReasonKind.NeverPlayed));
        }
        else
        {
            // A session dated in the future is only clock skew.
            var idle = game.LastPlayed is { } lastPlayed ? TimeSpan.FromTicks(Math.Max(0, (now - lastPlayed).Ticks)) : (TimeSpan?)null;
            if (idle >= UntouchedAfter) reasons.Add(new DrawReason(DrawReasonKind.LongUntouched, Duration: idle));
            else if (idle is not null && idle <= InProgressWindow) reasons.Add(new DrawReason(DrawReasonKind.RecentlyPlayed, Duration: idle));
            if (game.Playtime is { } playtime && playtime > TimeSpan.Zero && playtime <= BarelyPlayedLimit)
                reasons.Add(new DrawReason(DrawReasonKind.BarelyPlayed, Duration: playtime));
        }

        if (IsAcclaimedByPlayers(game.Metadata)) reasons.Add(new DrawReason(DrawReasonKind.Acclaimed, game.Metadata.ReviewPercentage));
        else if (IsAcclaimedByCritics(game.Metadata)) reasons.Add(new DrawReason(DrawReasonKind.CriticsChoice, game.Metadata.MetacriticScore));
        else if (game.Metadata.ReviewPercentage is >= WellReviewedPercentage and var share)
            reasons.Add(new DrawReason(DrawReasonKind.WellReviewed, share));
        if (FitsQuickSession(game)) reasons.Add(new DrawReason(DrawReasonKind.QuickSession));
        return reasons;
    }

    public static bool IsAcclaimed(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);
        return IsAcclaimedByPlayers(game.Metadata) || IsAcclaimedByCritics(game.Metadata);
    }

    /// <summary>A guess from store genres and tags, since Steam does not publish session length.</summary>
    public static bool FitsQuickSession(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);
        var tags = game.Metadata.StoreTagIds.Take(RelevantTagCount).ToArray();
        if (tags.Any(LongCommitmentTags.Contains)) return false;
        return tags.Any(QuickSessionTags.Contains)
            || game.Metadata.GenreIds.Any(genre => genre is CasualGenreId or RacingGenreId or SportsGenreId);
    }

    private static bool IsAcclaimedByCritics(GameMetadata metadata) => metadata.MetacriticScore >= AcclaimedMetacriticScore;

    private static bool IsAcclaimedByPlayers(GameMetadata metadata)
    {
        if (metadata.ReviewScore is { } score)
            return score >= OverwhelminglyPositiveReviewScore
                || (score >= VeryPositiveReviewScore && metadata.ReviewPercentage >= AcclaimedReviewPercentage);
        return metadata.ReviewPercentage >= AcclaimedReviewPercentage;
    }

    private static bool IsSecondChance(DrawCandidate candidate, DateTimeOffset now)
    {
        if (candidate.Playing) return false;
        var game = candidate.Game;
        if (game.Playtime is not { } playtime || playtime <= TimeSpan.Zero || playtime > SecondChanceLimit) return false;
        // Without a date the session is older than Steam's own records, which is old enough.
        return game.LastPlayed is not { } lastPlayed || now - lastPlayed >= UntouchedAfter;
    }

    private static bool IsInProgress(DrawCandidate candidate, DateTimeOffset now)
    {
        if (candidate.Playing) return true;
        var game = candidate.Game;
        return game.RecentPlaytime > TimeSpan.Zero
            || (game.LastPlayed is { } lastPlayed && now - lastPlayed <= InProgressWindow);
    }
}
