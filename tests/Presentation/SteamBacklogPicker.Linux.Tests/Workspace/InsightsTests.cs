using System;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class InsightsTests
{
    private const long Gigabyte = 1024L * 1024 * 1024;

    private static GameEntry[] Library() => new[]
    {
        Game(1, "Favorite", minutes: 6000, idleDays: 1, reviews: 90, genres: new[] { 1 }) with { RecentPlaytime = TimeSpan.FromHours(5) },
        Game(2, "Gem", minutes: 0, reviews: 98, genres: new[] { 1, 3 }, size: 60 * Gigabyte, state: InstallState.Installed),
        Game(3, "Dust", minutes: 0, reviews: 60, genres: new[] { 3 }, size: 20 * Gigabyte, state: InstallState.Installed),
        Game(4, "Shelf", minutes: 0),
        Game(5, "Unknown", genres: new[] { 1 }),
        Game(6, "Soundtrack", minutes: 0, category: ProductCategory.Soundtrack),
    };

    [Fact]
    public async Task Insights_ShouldSummarizeTheWholeLibraryRegardlessOfFilters()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.Insights.Should().BeNull("the report is only built when someone looks at it");
        fixture.ViewModel.SearchText = "nothing matches this";

        fixture.ViewModel.NavigateCommand.Execute("insights");

        var report = fixture.ViewModel.Insights!;
        fixture.ViewModel.ShowsInsights.Should().BeTrue();
        fixture.ViewModel.ShowsFilters.Should().BeFalse();
        report.Headline.Should().Be("75%");
        report.Quip.Should().Be("Technically, you collect icons.");
        report.Tiles.Select(tile => tile.ToString()).Should().Equal("Games: 5", "Never opened: 3", "Playtime: 100 h", "Last 2 weeks: 5 h");
        report.PlaytimeBars.Select(bar => bar.Value).Should().Equal("3", "0", "0", "0", "0", "1");
        report.PlaytimeBars[0].Should().Match<InsightBar>(bar => bar.Fraction == 1 && bar.Detail == "Never opened: 3 games, 75% of the total.");
        report.GenreBars.Select(bar => bar.Label).Should().Equal("Action", "RPG");
        report.GenreBars[0].Detail.Should().Be("Action: 3 games. Never opened: 1. Playtime: 100 h.");
        report.MostPlayed.Should().ContainSingle(game => game.Title == "Favorite" && game.Value == "100 h");
        report.ForgottenGems.Should().ContainSingle(game => game.Title == "Gem" && game.Value == "98%");
        report.IdleGames.Select(game => game.Value).Should().Equal("60\u00A0GB", "20\u00A0GB");
        report.IdleHelp.Should().Be("Installed and never opened: 2 games, using 80\u00A0GB.");
        report.Projection.Should().Be("Untouched pile: 3 games. Assuming 10 h per game and your pace over the last two weeks (5 h), you will be done in 2 months.");
        report.FollowThrough.Should().Be("Draw a few games and come back to be judged.");
        report.Untracked.Should().Be("No activity record: 1 game. Left out of the percentages.");
    }

    [Fact]
    public async Task OpenInsightCommand_ShouldListExactlyTheGamesBehindTheBar()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.SetBacklogStatus(fixture.Card(4), BacklogStatus.Hidden);
        fixture.ViewModel.NavigateCommand.Execute("insights");
        var report = fixture.ViewModel.Insights!;

        foreach (var bar in report.PlaytimeBars.Concat(report.GenreBars))
        {
            fixture.ViewModel.NavigateCommand.Execute("insights");
            fixture.ViewModel.OpenInsightCommand.Execute(bar);
            fixture.ViewModel.IsLibraryPage.Should().BeTrue();
            fixture.ViewModel.VisibleGames.Should().HaveCount(int.Parse(bar.Value), $"the bar '{bar.Label}' promised that");
        }
    }

    [Fact]
    public async Task Insights_ShouldFollowChangesWhileThePageIsOpen()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.NavigateCommand.Execute("insights");
        fixture.ViewModel.Insights!.Projection.Should().Contain("3 games");

        fixture.ViewModel.SetBacklogStatus(fixture.Card(4), BacklogStatus.Completed);
        fixture.ViewModel.Insights!.Projection.Should().Contain("2 games", "a finished game is not pending anymore");

        await fixture.ChangeLanguageAsync("pt-BR");
        fixture.ViewModel.Insights!.Quip.Should().Be("Tecnicamente, você coleciona ícones.");

        fixture.ViewModel.NavigateCommand.Execute("discover");
        var closed = fixture.ViewModel.Insights;
        await fixture.RefreshAsync(Library().Take(1).ToArray());
        fixture.ViewModel.Insights.Should().BeSameAs(closed, "a closed page costs nothing");
        fixture.ViewModel.NavigateCommand.Execute("insights");
        fixture.ViewModel.Insights!.Headline.Should().Be("0%");
        fixture.ViewModel.Insights.Projection.Should().StartWith("Nenhum jogo intocado.");
    }

    [Fact]
    public async Task Insights_ShouldReportHowManyDrawsWerePlayed()
    {
        using var fixture = await OpenAsync(Library());
        fixture.Backlog.RecordDraw("local", Library()[1]);
        fixture.Backlog.RecordDraw("local", Library()[1]);
        fixture.Backlog.RecordDraw("local", Library()[0]);
        fixture.Backlog.RecordDraw("local", Library()[4]);
        await fixture.RefreshAsync(Library().Select(game => game.Id.SteamAppId == 1 ? game with { LastPlayed = DateTimeOffset.UtcNow.AddHours(1) } : game).ToArray());

        fixture.ViewModel.NavigateCommand.Execute("insights");

        fixture.ViewModel.Insights!.FollowThrough.Should().Be("Of the latest games drawn, you played 1 of 2.", "repeated and untracked games do not count twice or at all");
    }

    [Fact]
    public async Task Insights_ShouldAdmitThatThereIsNoData()
    {
        using var fixture = await OpenAsync(Game(1, "Unknown"));

        fixture.ViewModel.NavigateCommand.Execute("insights");

        fixture.ViewModel.ShowsInsights.Should().BeFalse();
    }
}
