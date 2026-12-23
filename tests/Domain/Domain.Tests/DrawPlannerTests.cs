using System;
using System.Linq;
using Domain;
using Domain.Selection;
using FluentAssertions;
using Xunit;

namespace Domain.Tests;

public sealed class DrawPlannerTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 23, 12, 0, 0, TimeSpan.Zero);

    [Fact]
    public void Matches_ShouldAcceptEveryGameInOpenModes()
    {
        var game = new DrawCandidate(new GameEntry());

        DrawPlanner.Matches(DrawMode.Surprise, game, Now).Should().BeTrue();
        DrawPlanner.Matches(DrawMode.Curated, game, Now).Should().BeTrue();
    }

    [Fact]
    public void Matches_ShouldOnlyTreatConfirmedZeroPlaytimeAsNeverPlayed()
    {
        DrawPlanner.Matches(DrawMode.NeverPlayed, Candidate(playtimeMinutes: 0), Now).Should().BeTrue();
        DrawPlanner.Matches(DrawMode.NeverPlayed, Candidate(playtimeMinutes: 1), Now).Should().BeFalse();
        DrawPlanner.Matches(DrawMode.NeverPlayed, Candidate(), Now).Should().BeFalse("unknown is not the same as untouched");
    }

    [Theory]
    [InlineData(60, 90, true)]
    [InlineData(60, 89, false)]
    [InlineData(300, 400, true)]
    [InlineData(301, 400, false)]
    [InlineData(0, null, false)]
    [InlineData(60, null, true)]
    public void Matches_ShouldGiveASecondChanceOnlyToBarelyPlayedAndForgottenGames(int minutes, int? idleDays, bool expected)
        => DrawPlanner.Matches(DrawMode.SecondChance, Candidate(minutes, idleDays), Now).Should().Be(expected);

    [Fact]
    public void Matches_ShouldNotGiveASecondChanceToAGameInProgress()
        => DrawPlanner.Matches(DrawMode.SecondChance, Candidate(60, 400) with { Playing = true }, Now).Should().BeFalse();

    [Fact]
    public void Matches_ShouldContinueGamesInProgress()
    {
        DrawPlanner.Matches(DrawMode.Continue, Candidate(500, 30), Now).Should().BeTrue();
        DrawPlanner.Matches(DrawMode.Continue, Candidate(500, 31), Now).Should().BeFalse();
        DrawPlanner.Matches(DrawMode.Continue, Candidate(500, 400) with { Playing = true }, Now).Should().BeTrue();
        DrawPlanner.Matches(DrawMode.Continue, new DrawCandidate(new GameEntry { RecentPlaytime = TimeSpan.FromMinutes(1) }), Now)
            .Should().BeTrue();
    }

    [Theory]
    [InlineData(97, 9, null, true)]
    [InlineData(92, 8, null, true)]
    [InlineData(89, 8, null, false)]
    [InlineData(100, 7, null, false)]
    [InlineData(91, null, null, true)]
    [InlineData(null, null, 85, true)]
    [InlineData(null, null, 84, false)]
    [InlineData(null, null, null, false)]
    public void IsAcclaimed_ShouldRequireEnoughReviews(int? percentage, int? score, int? metacritic, bool expected)
        => DrawPlanner.IsAcclaimed(new GameEntry
        {
            Metadata = new GameMetadata { ReviewPercentage = percentage, ReviewScore = score, MetacriticScore = metacritic }
        }).Should().Be(expected);

    [Fact]
    public void FitsQuickSession_ShouldTrustOnlyTheMostRelevantTags()
    {
        GameEntry Tagged(params int[] tags) => new() { Metadata = new GameMetadata { StoreTagIds = tags } };

        DrawPlanner.FitsQuickSession(Tagged(1716)).Should().BeTrue();
        DrawPlanner.FitsQuickSession(Tagged(1716, 122)).Should().BeFalse("a long commitment tag wins");
        DrawPlanner.FitsQuickSession(Tagged(1, 2, 3, 4, 5, 6, 1716)).Should().BeFalse("the seventh tag is noise");
        DrawPlanner.FitsQuickSession(new GameEntry { Metadata = new GameMetadata { GenreIds = new[] { 9 } } }).Should().BeTrue();
        DrawPlanner.FitsQuickSession(new GameEntry()).Should().BeFalse();
    }

    [Fact]
    public void Weight_ShouldOnlyChangeTheOddsInCuratedMode()
    {
        var wanted = Candidate(playtimeMinutes: 0, reviews: 97) with { WantToPlay = true };
        var worn = Candidate(playtimeMinutes: 60_000, idleDays: 3, reviews: 40);

        foreach (var mode in Enum.GetValues<DrawMode>().Where(mode => mode != DrawMode.Curated))
        {
            DrawPlanner.Weight(mode, wanted, Now).Should().Be(1);
            DrawPlanner.Weight(mode, worn, Now).Should().Be(1);
        }

        DrawPlanner.Weight(DrawMode.Curated, wanted, Now).Should().BeGreaterThan(5);
        DrawPlanner.Weight(DrawMode.Curated, worn, Now).Should().BeInRange(0.01, 0.5, "every game keeps a chance");
        DrawPlanner.Weight(DrawMode.Curated, Candidate(), Now).Should().Be(1, "unknown data is neutral");
    }

    [Fact]
    public void Explain_ShouldListFactsFromStrongestToWeakest()
    {
        var reasons = DrawPlanner.Explain(Candidate(90, 800, 96) with { WantToPlay = true }, Now);

        reasons.Select(reason => reason.Kind).Should().Equal(
            DrawReasonKind.WantToPlay, DrawReasonKind.LongUntouched, DrawReasonKind.BarelyPlayed, DrawReasonKind.Acclaimed);
        reasons[1].Duration.Should().Be(TimeSpan.FromDays(800));
        reasons[2].Duration.Should().Be(TimeSpan.FromMinutes(90));
        reasons[3].Score.Should().Be(96);
    }

    [Fact]
    public void Explain_ShouldNotPassOffACriticsScoreAsPlayerReviews()
    {
        var game = new GameEntry { Metadata = new GameMetadata { ReviewPercentage = 55, ReviewScore = 5, MetacriticScore = 91 } };

        DrawPlanner.Explain(new DrawCandidate(game), Now).Should().Equal(new DrawReason(DrawReasonKind.CriticsChoice, 91));
    }

    [Fact]
    public void DailyPicks_ShouldStayStableDuringTheDayAndRotateAfterwards()
    {
        var library = Enumerable.Range(1, 200).Select(id => new DrawCandidate(new GameEntry { Id = GameIdentifier.ForSteam((uint)id), Title = $"Game {id}" })).ToArray();

        var morning = DailyPicks.Choose(library, Now, 4);
        var evening = DailyPicks.Choose(library.Reverse(), Now.AddHours(9), 4);
        var tomorrow = DailyPicks.Choose(library, Now.AddDays(1), 4);

        evening.Should().Equal(morning, "neither the hour nor the library order matters");
        tomorrow.Should().NotEqual(morning);
        DailyPicks.Choose(library.Except(morning.Take(1)), Now, 4).Take(3).Should().Equal(morning.Skip(1), "the remaining picks keep their place");
        Enumerable.Range(0, 60).SelectMany(day => DailyPicks.Choose(library, Now.AddDays(day), 4)).Distinct().Should().HaveCountGreaterThan(120, "equal games should all get their turn");
    }

    [Fact]
    public void DailyPicks_ShouldPreferGamesThatFitThePlayer()
    {
        var plain = Enumerable.Range(1, 300).Select(id => new DrawCandidate(new GameEntry { Id = GameIdentifier.ForSteam((uint)id) }));
        var gems = Enumerable.Range(1001, 12).Select(id => new DrawCandidate(new GameEntry
        {
            Id = GameIdentifier.ForSteam((uint)id), Playtime = TimeSpan.Zero, Metadata = new GameMetadata { ReviewPercentage = 96, ReviewScore = 9 }
        }, WantToPlay: true)).ToArray();
        var library = plain.Concat(gems).ToArray();

        var picks = Enumerable.Range(0, 30).SelectMany(day => DailyPicks.Choose(library, Now.AddDays(day), 4)).ToArray();

        picks.Count(gems.Contains).Should().BeGreaterThan(100, "twelve wanted gems should dominate 300 unknown games");
        DailyPicks.Choose(Array.Empty<DrawCandidate>(), Now, 4).Should().BeEmpty();
        DailyPicks.Choose(library, Now, 0).Should().BeEmpty();
    }

    [Fact]
    public void Explain_ShouldNotInventReasons()
    {
        DrawPlanner.Explain(Candidate(), Now).Should().BeEmpty();
        DrawPlanner.Explain(Candidate(playtimeMinutes: 0), Now).Should().ContainSingle(reason => reason.Kind == DrawReasonKind.NeverPlayed);
        // A clock that runs behind must not produce a negative idle time.
        DrawPlanner.Explain(Candidate(600, -2), Now).Should()
            .ContainSingle(reason => reason.Kind == DrawReasonKind.RecentlyPlayed && reason.Duration == TimeSpan.Zero);
    }

    [Fact]
    public void Sample_ShouldReturnDistinctItemsAndRespectWeights()
    {
        var random = new Random(7);
        var items = Enumerable.Range(1, 50).ToArray();

        WeightedSampler.Sample(items, _ => 1, 8, random).Should().HaveCount(8).And.OnlyHaveUniqueItems();
        WeightedSampler.Sample(items, _ => 1, 80, random).Should().HaveCount(50);
        WeightedSampler.Sample(items, item => item == 3 ? 1 : 0, 8, random).Should().Equal(3);
        WeightedSampler.Sample(items, _ => double.NaN, 8, random).Should().BeEmpty();
        WeightedSampler.Sample(items, _ => 1, 0, random).Should().BeEmpty();

        var heavyFirst = Enumerable.Range(0, 2000)
            .Count(_ => WeightedSampler.Sample(new[] { "light", "heavy" }, item => item == "heavy" ? 9 : 1, 1, random)[0] == "heavy");
        heavyFirst.Should().BeInRange(1720, 1880, "nine out of ten draws should pick the heavier item");
    }

    private static DrawCandidate Candidate(int? playtimeMinutes = null, int? idleDays = null, int? reviews = null) => new(new GameEntry
    {
        Id = GameIdentifier.ForSteam(1),
        Title = "Candidate",
        InstallState = InstallState.Available,
        Playtime = playtimeMinutes is { } minutes ? TimeSpan.FromMinutes(minutes) : null,
        LastPlayed = idleDays is { } days ? Now.AddDays(-days) : null,
        Metadata = new GameMetadata { ReviewPercentage = reviews }
    });
}
