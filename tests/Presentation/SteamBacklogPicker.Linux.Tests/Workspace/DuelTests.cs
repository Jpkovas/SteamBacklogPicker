using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using FluentAssertions;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class DuelTests
{
    private static GameEntry[] Library(int count) => Enumerable.Range(1, count).Select(id => Game((uint)id, $"Game {id:D2}", minutes: 0)).ToArray();

    [Fact]
    public async Task Duel_ShouldReduceEightGamesToOneChampion()
    {
        using var fixture = await OpenAsync(Library(20));
        var vm = fixture.ViewModel;
        vm.NavigateCommand.Execute("duel");
        vm.IsDuelIdle.Should().BeTrue();
        vm.DuelIntro.Should().Be("The bracket draws 8 games from 20 games. You only choose between two at a time.");

        vm.StartDuelCommand.Execute(null);
        vm.DuelProgress.Should().Be("Quarterfinals, match 1 of 4");
        var champion = string.Empty;
        for (var match = 0; match < 7; match++)
        {
            vm.IsDuelRunning.Should().BeTrue();
            vm.DuelCompletion.Should().BeApproximately(match / 7d, 0.001);
            champion = vm.DuelRight!.Title;
            vm.DuelRightAutomation.Should().Be("Choose " + champion);
            vm.ChooseDuelCommand.Execute("right");
        }

        vm.IsDuelFinished.Should().BeTrue();
        vm.DuelChampion!.Title.Should().Be(champion);
        vm.DuelLeft.Should().BeNull();
        vm.SelectedGame.Title.Should().Be(champion, "launching is one click away");
        vm.StatusMessage.Should().Be("Duel winner: " + champion);
        vm.History.Should().ContainSingle(row => row.Title == champion);
        fixture.Engine.GetHistory().Should().ContainSingle(entry => entry.Title == champion);
        fixture.Toasts.Titles.Should().BeEmpty("the player just chose it and needs no notification");
        vm.UndoDuelCommand.CanExecute(null).Should().BeFalse("the result is already in the history");
        vm.StartDuelCommand.CanExecute(null).Should().BeTrue();
    }

    [Fact]
    public async Task UndoDuelCommand_ShouldWalkBackThroughRounds()
    {
        using var fixture = await OpenAsync(Library(4));
        var vm = fixture.ViewModel;
        vm.StartDuelCommand.Execute(null);
        vm.UndoDuelCommand.CanExecute(null).Should().BeFalse();
        var opening = (vm.DuelLeft!.Title, vm.DuelRight!.Title);

        vm.ChooseDuelCommand.Execute("left");
        vm.ChooseDuelCommand.Execute("left");
        vm.DuelProgress.Should().Be("Final, match 1 of 1");
        vm.UndoDuelCommand.Execute(null);
        vm.DuelProgress.Should().Be("Semifinals, match 2 of 2");
        vm.UndoDuelCommand.Execute(null);

        (vm.DuelLeft!.Title, vm.DuelRight!.Title).Should().Be(opening);
        vm.UndoDuelCommand.CanExecute(null).Should().BeFalse();
        vm.QuitDuelCommand.Execute(null);
        vm.IsDuelIdle.Should().BeTrue();
        vm.QuitDuelCommand.CanExecute(null).Should().BeFalse();
    }

    [Fact]
    public async Task StartDuelCommand_ShouldRespectTheModeAndTheFilters()
    {
        var games = Library(6).Append(Game(50, "Played", minutes: 600, idleDays: 2)).Append(Game(51, "Also played", minutes: 700, idleDays: 3)).ToArray();
        using var fixture = await OpenAsync(games);
        var vm = fixture.ViewModel;

        vm.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Continue));
        vm.StartDuelCommand.Execute(null);
        new[] { vm.DuelLeft!.Title, vm.DuelRight!.Title }.Should().BeEquivalentTo("Played", "Also played");
        vm.QuitDuelCommand.Execute(null);

        vm.SearchText = "also";
        vm.CanStartDuel.Should().BeFalse();
        vm.StartDuelCommand.CanExecute(null).Should().BeFalse();
        vm.DuelIntro.Should().StartWith("Not enough fighters");
    }

    [Fact]
    public async Task Duel_ShouldSurviveUpdatesButNotAMissingContender()
    {
        using var fixture = await OpenAsync(Library(2));
        var vm = fixture.ViewModel;
        vm.StartDuelCommand.Execute(null);

        await fixture.RefreshAsync(Library(2).Select(game => game with { Title = game.Title + " Remastered" }).ToArray());
        vm.DuelLeft!.Title.Should().EndWith("Remastered");
        vm.IsDuelRunning.Should().BeTrue();

        await fixture.RefreshAsync(Library(1));
        vm.IsDuelIdle.Should().BeTrue();
    }

    [Fact]
    public async Task DuelResult_ShouldUseTheCurrentDataOfTheChampion()
    {
        using var fixture = await OpenAsync(Library(2));
        var vm = fixture.ViewModel;
        vm.StartDuelCommand.Execute(null);
        // Names and installations can arrive while the player is still deciding.
        await fixture.RefreshAsync(Library(2).Select(game => game with { Title = game.Title + " Remastered", InstallState = InstallState.Installed }).ToArray());

        vm.ChooseDuelCommand.Execute("left");

        vm.SelectedGame.Title.Should().Be(vm.DuelChampion!.Title).And.EndWith("Remastered");
        vm.SelectedGame.CanLaunch.Should().BeTrue();
        vm.StatusMessage.Should().EndWith("Remastered");
        vm.History.Should().ContainSingle(row => row.Title.EndsWith("Remastered"));
    }

    [Fact]
    public async Task DuelResult_ShouldEndWithThePageWhileARunningDuelWaits()
    {
        using var fixture = await OpenAsync(Library(4));
        var vm = fixture.ViewModel;
        vm.NavigateCommand.Execute("duel");
        vm.StartDuelCommand.Execute(null);
        vm.ChooseDuelCommand.Execute("left");
        vm.NavigateCommand.Execute("library");
        vm.NavigateCommand.Execute("duel");
        vm.DuelProgress.Should().Be("Semifinals, match 2 of 2", "looking something up should not cost the bracket");

        vm.ChooseDuelCommand.Execute("left");
        vm.ChooseDuelCommand.Execute("left");
        var champion = vm.DuelChampion!;
        vm.SelectGameCommand.Execute(champion);

        vm.IsDiscoverPage.Should().BeTrue();
        vm.SelectedGame.Title.Should().Be(champion.Title);
        vm.IsDuelIdle.Should().BeTrue("the play button of a stale result would launch whatever is selected now");
    }

    [Fact]
    public async Task DuelResult_ShouldEndWhenAnotherGameTakesTheSelection()
    {
        var games = Library(3).Select(game => game with { InstallState = InstallState.Installed }).ToArray();
        using var fixture = await OpenAsync(games);
        var vm = fixture.ViewModel;
        vm.Preferences.RequireInstalled = true;
        vm.NavigateCommand.Execute("duel");
        vm.StartDuelCommand.Execute(null);
        vm.ChooseDuelCommand.Execute("left");
        var champion = vm.DuelChampion!.AppId;

        await fixture.RefreshAsync(games.Select(game => game.SteamAppId == champion ? game with { InstallState = InstallState.Available } : game).ToArray());

        vm.SelectedGame.Title.Should().NotBe($"Game {champion:D2}", "the champion no longer fits the filters");
        vm.IsDuelIdle.Should().BeTrue();
    }

    [Fact]
    public async Task DuelResult_ShouldEndWhenADrawInProgressTakesTheSelection()
    {
        using var fixture = await OpenAsync(Library(2));
        var vm = fixture.ViewModel;
        vm.IsMotionAllowed = true;
        vm.NavigateCommand.Execute("duel");
        vm.StartDuelCommand.Execute(null);
        vm.DrawCommand.Execute(null);
        await WaitUntilAsync(() => vm.IsRevealing);
        var drawn = fixture.Engine.GetHistory().Single().Title;

        vm.ChooseDuelCommand.Execute(vm.DuelLeft!.Title == drawn ? "right" : "left");
        vm.DuelChampion!.Title.Should().NotBe(drawn);
        await WaitUntilAsync(() => !vm.IsDrawing);

        vm.SelectedGame.Title.Should().Be(drawn);
        vm.IsDuelIdle.Should().BeTrue("the play button of the result would launch the drawn game");
    }

    [Fact]
    public async Task Duel_ShouldKeepTheChampionEvenWhenTheHistoryCannotBeSaved()
    {
        using var fixture = await OpenAsync(Library(2));
        var vm = fixture.ViewModel;
        vm.StartDuelCommand.Execute(null);
        fixture.BlockSettingsFile();

        vm.ChooseDuelCommand.Execute("left");

        vm.IsDuelFinished.Should().BeTrue();
        vm.HasSelection.Should().BeTrue();
        vm.History.Should().BeEmpty();
        vm.StatusMessage.Should().NotStartWith("Duel winner", "the failure has to be visible");
    }
}
