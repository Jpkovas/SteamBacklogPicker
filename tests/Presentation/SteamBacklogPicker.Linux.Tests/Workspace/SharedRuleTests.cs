using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Domain;
using Domain.Duel;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Store;
using Xunit;
using WorkspaceTestUtilities;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

/// <summary>
/// The macOS app is written in Swift and repeats the rules of this one. Both read the same cases, so a rule cannot
/// change on one side only. The other half is SharedRuleTests.swift.
/// </summary>
public sealed class SharedRuleTests
{
    private static readonly SharedRules Shared = SharedRules.Load();

    [Fact]
    public void GameRules_ShouldMatchTheSharedCases()
    {
        Shared.Games.Should().NotBeEmpty();
        foreach (var expected in Shared.Games)
        {
            var game = expected.Facts.ToGame(1, Shared.Now);
            var candidate = new DrawCandidate(game);
            var title = expected.Facts.Title;

            PlaytimeBands.Of(game)?.ToString().Should().Be(expected.Band, title);
            Enum.GetValues<DrawMode>().Except(new[] { DrawMode.Surprise, DrawMode.Curated })
                .Where(mode => DrawPlanner.Matches(mode, candidate, Shared.Now)).Select(mode => mode.ToString())
                .Should().Equal(expected.Modes, title);
            DrawPlanner.Weight(DrawMode.Curated, candidate, Shared.Now).Should().BeApproximately(expected.Affinity, 1e-6, title);
            foreach (var (language, words) in expected.Says)
            {
                var formatter = Formatter(language);
                DrawPlanner.Explain(candidate, Shared.Now).Select(reason => formatter.Reason(reason, game, Shared.Now))
                    .Should().Equal(words.Reasons, title);
                formatter.Activity(game, Shared.Now).Should().Be(words.Activity, title);
                formatter.Description(game).Should().Be(words.Description, title);
            }
        }
    }

    [Fact]
    public async Task Report_ShouldMatchTheSharedCases()
    {
        Shared.Now.Should().Be(WorkspaceFixture.Now, "the report uses the clock of the fixture");
        var library = Shared.Games.Select((game, index) => game.Facts.ToGame((uint)index + 1, Shared.Now)).ToArray();
        foreach (var (language, expected) in Shared.Report)
        {
            using var fixture = new WorkspaceFixture(library, language, null);
            await fixture.ViewModel.InitializeAsync();
            fixture.ViewModel.NavigateCommand.Execute("insights");
            var report = fixture.ViewModel.Insights!;

            report.Headline.Should().Be(expected.Headline);
            report.Quip.Should().Be(expected.Quip);
            report.Tiles.Select(tile => tile.ToString()).Should().Equal(expected.Tiles);
            report.PlaytimeBars.Select(bar => bar.Detail).Should().Equal(expected.PlaytimeBars);
            report.GenreBars.Select(bar => bar.Detail).Should().Equal(expected.GenreBars);
            report.MostPlayed.Select(game => game.ToString()).Should().Equal(expected.MostPlayed);
            report.MostPlayedHelp.Should().Be(expected.MostPlayedHelp);
            report.ForgottenGems.Select(game => game.ToString()).Should().Equal(expected.ForgottenGems);
            report.ForgottenGemsHelp.Should().Be(expected.ForgottenGemsHelp);
            report.IdleGames.Select(game => game.ToString()).Should().Equal(expected.IdleGames);
            report.IdleHelp.Should().Be(expected.IdleHelp);
            report.Projection.Should().Be(expected.Projection);
            report.Untracked.Should().Be(expected.Untracked);
        }
    }

    [Fact]
    public void Duels_ShouldMatchTheSharedCases()
    {
        Shared.DuelSizes.Should().NotBeEmpty();
        foreach (var pair in Shared.DuelSizes) DuelBracket.SizeFor(pair[0]).Should().Be(pair[1], $"there are {pair[0]} games");
        Shared.Duels.Should().NotBeEmpty();
        foreach (var expected in Shared.Duels)
        {
            var bracket = DuelBracket.Create(expected.Contenders.Select((title, index) =>
                new GameEntry { Id = GameIdentifier.ForSteam((uint)index + 1), Title = title.ToString() }));
            var matches = new List<string>();
            foreach (var choice in expected.Choices)
            {
                var alive = string.Concat(bracket.Contenders.Select(game => game.Title));
                matches.Add($"{bracket.ContendersInRound}, {bracket.Match} of {bracket.MatchesInRound}: {bracket.Left!.Title} x {bracket.Right!.Title} ({alive})");
                bracket = bracket.Choose(choice == 'L' ? DuelSide.Left : DuelSide.Right);
            }

            matches.Should().Equal(expected.Matches);
            bracket.Champion!.Title.Should().Be(expected.Champion);
        }
    }

    [Fact]
    public void Texts_ShouldMatchTheSharedCases()
    {
        Shared.Texts.Should().NotBeEmpty();
        foreach (var expected in Shared.Texts)
        {
            Write(Formatter("en-US"), expected).Should().Be(expected.English, $"{expected.Kind} {expected.Value}");
            Write(Formatter("pt-BR"), expected).Should().Be(expected.Portuguese, $"{expected.Kind} {expected.Value}");
        }
    }

    [Fact]
    public void QuickSessionTags_ShouldMatchTheSharedCases()
    {
        const int Roguelike = 1716;
        static bool Fits(params int[] tags) => DrawPlanner.FitsQuickSession(new GameEntry { Metadata = new GameMetadata { StoreTagIds = tags } });

        var tags = StoreVocabulary.Default.TagIds.Order().ToArray();

        tags.Where(tag => Fits(tag)).Should().Equal(Shared.QuickSessionTags);
        tags.Where(tag => !Fits(Roguelike, tag)).Should().Equal(Shared.LongCommitmentTags);
    }

    private static string Write(GameTextFormatter formatter, SharedText text) => text.Kind switch
    {
        "playtime" => formatter.Playtime(TimeSpan.FromMinutes(text.Value)),
        "span" => formatter.Span(TimeSpan.FromDays(text.Value)),
        "forecast" => formatter.Forecast(TimeSpan.FromDays(text.Value)),
        "size" => formatter.Size((long)text.Value),
        "percentage" => formatter.Percentage(text.Value),
        "quip" => formatter.Quip(text.Value),
        "odds" => formatter.Odds(text.Value),
        "number" => formatter.Number((int)text.Value),
        _ => throw new InvalidDataException($"Unknown text kind '{text.Kind}'."),
    };

    private static GameTextFormatter Formatter(string language)
    {
        var localization = new LocalizationService();
        localization.SetLanguage(language);
        return new GameTextFormatter(localization, StoreVocabulary.Default);
    }

    private sealed record SharedRules(
        DateTimeOffset Now,
        SharedGame[] Games,
        Dictionary<string, SharedReport> Report,
        SharedText[] Texts,
        int[][] DuelSizes,
        SharedDuel[] Duels,
        int[] QuickSessionTags,
        int[] LongCommitmentTags)
    {
        public static SharedRules Load()
        {
            var path = Path.Combine(AppContext.BaseDirectory, "SharedCases", "backlog-rules.json");
            return JsonSerializer.Deserialize<SharedRules>(File.ReadAllText(path), new JsonSerializerOptions(JsonSerializerDefaults.Web))!;
        }
    }

    private sealed record SharedGame(SharedFacts Facts, string? Band, string[] Modes, double Affinity, Dictionary<string, SharedWords> Says);

    private sealed record SharedWords(string[] Reasons, string Activity = "", string Description = "");

    private sealed record SharedFacts(
        string Title,
        int? Minutes = null,
        int? RecentMinutes = null,
        double? IdleDays = null,
        bool Installed = false,
        long? Size = null,
        string Category = "game",
        int[]? Genres = null,
        int[]? Tags = null,
        int? Reviews = null,
        int? ReviewScore = null,
        int? Metacritic = null,
        string? Developer = null)
    {
        public GameEntry ToGame(uint id, DateTimeOffset now) => new()
        {
            Id = GameIdentifier.ForSteam(id),
            Title = Title,
            OwnershipType = OwnershipType.Owned,
            InstallState = Installed ? InstallState.Installed : InstallState.Available,
            ProductCategory = Enum.Parse<ProductCategory>(Category, ignoreCase: true),
            SizeOnDisk = Size,
            Playtime = Minutes is { } played ? TimeSpan.FromMinutes(played) : null,
            RecentPlaytime = RecentMinutes is { } recent ? TimeSpan.FromMinutes(recent) : null,
            LastPlayed = IdleDays is { } days ? now.AddDays(-days) : null,
            Metadata = new GameMetadata
            {
                GenreIds = Genres ?? Array.Empty<int>(),
                StoreTagIds = Tags ?? Array.Empty<int>(),
                ReviewPercentage = Reviews,
                ReviewScore = ReviewScore,
                MetacriticScore = Metacritic,
                Developer = Developer,
            },
        };
    }

    private sealed record SharedReport(
        string Headline,
        string Quip,
        string[] Tiles,
        string[] PlaytimeBars,
        string[] GenreBars,
        string[] MostPlayed,
        string MostPlayedHelp,
        string[] ForgottenGems,
        string ForgottenGemsHelp,
        string[] IdleGames,
        string IdleHelp,
        string Projection,
        string Untracked);

    private sealed record SharedDuel(string Contenders, string Choices, string[] Matches, string Champion);

    private sealed record SharedText(
        string Kind,
        double Value,
        [property: System.Text.Json.Serialization.JsonPropertyName("en-US")] string English,
        [property: System.Text.Json.Serialization.JsonPropertyName("pt-BR")] string Portuguese);
}
