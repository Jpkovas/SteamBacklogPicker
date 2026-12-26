using System;
using System.Linq;
using Domain;
using Domain.Insights;
using FluentAssertions;
using Xunit;

namespace Domain.Tests;

public sealed class BacklogAnalyzerTests
{
    [Fact]
    public void Analyze_ShouldReturnEmptyReportWithoutGames()
    {
        BacklogAnalyzer.Analyze(Array.Empty<GameEntry>()).Should().BeSameAs(BacklogInsights.Empty);
        BacklogAnalyzer.Analyze(new[] { Game(1) with { ProductCategory = ProductCategory.Soundtrack } })
            .Should().BeSameAs(BacklogInsights.Empty);
    }

    [Fact]
    public void Analyze_ShouldKeepUnknownActivityOutOfPercentages()
    {
        var report = BacklogAnalyzer.Analyze(new[] { Game(1, 0), Game(2, 0), Game(3, 600), Game(4) });

        report.TotalGames.Should().Be(4);
        report.TrackedGames.Should().Be(3);
        report.NeverPlayed.Should().Be(2);
        report.Played.Should().Be(1);
        report.NeverPlayedRatio.Should().BeApproximately(2d / 3, 0.0001);
        report.TotalPlaytime.Should().Be(TimeSpan.FromHours(10));
        report.PlaytimeBands.Sum(band => band.Count).Should().Be(3);
        report.PlaytimeBands.Select(band => band.Band).Should().Equal(PlaytimeBands.All);
    }

    [Fact]
    public void Analyze_ShouldRankGenresAndMostPlayedGames()
    {
        var games = new[]
        {
            Game(1, 6000) with { Metadata = new GameMetadata { GenreIds = new[] { 3, 1, 3 } } },
            Game(2, 0) with { Metadata = new GameMetadata { GenreIds = new[] { 1 } } },
            Game(3, 60) with { Metadata = new GameMetadata { GenreIds = new[] { 23 } } }
        };

        var report = BacklogAnalyzer.Analyze(games);

        report.Genres.Select(genre => genre.GenreId).Should().Equal(1, 3, 23);
        report.Genres[0].Should().Be(new GenreInsight(1, 2, 1, TimeSpan.FromHours(100)));
        report.Genres[1].Games.Should().Be(1, "a repeated genre must not count twice");
        report.MostPlayed.Select(game => game.SteamAppId).Should().Equal(1u, 3u);
        report.MostPlayedShare.Should().BeApproximately(1, 0.0001);
    }

    [Fact]
    public void Analyze_ShouldHighlightForgottenGemsAndIdleInstallations()
    {
        var acclaimed = new GameMetadata { ReviewPercentage = 96, ReviewScore = 9 };
        var games = new[]
        {
            Game(1, 0) with { Metadata = acclaimed, InstallState = InstallState.Installed, SizeOnDisk = 50 },
            Game(2, 30) with { Metadata = acclaimed },
            Game(3, 90) with { Metadata = acclaimed },
            Game(4, 0) with { InstallState = InstallState.Installed, SizeOnDisk = 900 },
            Game(5, 0) with { InstallState = InstallState.Installed },
            Game(6, 0) with { Metadata = acclaimed }
        };

        var report = BacklogAnalyzer.Analyze(games, game => game.SteamAppId == 6);

        report.ForgottenGems.Select(game => game.SteamAppId).Should().Equal(1u, 2u);
        report.IdleInstallations.Should().Be(new IdleInstallations(3, 950));
        report.LargestIdleGames.Select(game => game.SteamAppId).Should().Equal(4u, 1u);
    }

    [Fact]
    public void Analyze_ShouldProjectBacklogFromRecentPace()
    {
        // 26 untouched games at 10 hours each, playing 10 hours every two weeks: one year.
        var games = Enumerable.Range(1, 26).Select(id => Game((uint)id, 0))
            .Append(Game(100, 6000) with { RecentPlaytime = TimeSpan.FromHours(10) }).ToArray();

        var projection = BacklogAnalyzer.Analyze(games).Projection!;

        projection.Games.Should().Be(26);
        projection.AssumedPlaytimePerGame.Should().Be(TimeSpan.FromHours(10));
        projection.Duration.Should().Be(TimeSpan.FromDays(364));
    }

    [Fact]
    public void Analyze_ShouldNotProjectWithoutPaceOrPendingGames()
    {
        BacklogAnalyzer.Analyze(new[] { Game(1, 0) }).Projection!.Duration.Should().BeNull();
        BacklogAnalyzer.Analyze(new[] { Game(1, 60) }).Projection.Should().BeNull();
        BacklogAnalyzer.Analyze(new[] { Game(1, 0) }, _ => true).Projection.Should().BeNull("settled games are not pending");
    }

    [Fact]
    public void Analyze_ShouldKeepExtremeProjectionsRepresentable()
    {
        var games = Enumerable.Range(1, 20_000).Select(id => Game((uint)id, 0))
            .Append(Game(90_000, 1) with { RecentPlaytime = TimeSpan.FromMinutes(1) });

        BacklogAnalyzer.Analyze(games).Projection!.Duration.Should().Be(TimeSpan.FromDays(365_000));
    }

    private static GameEntry Game(uint id, int? minutes = null) => new()
    {
        Id = GameIdentifier.ForSteam(id),
        Title = $"Game {id}",
        InstallState = InstallState.Available,
        Playtime = minutes is { } value ? TimeSpan.FromMinutes(value) : null
    };
}
