using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Preferences;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class DrawModeTests
{
    private static GameEntry[] Library() => new[]
    {
        Game(10, "Untouched", minutes: 0, reviews: 97),
        Game(20, "Abandoned", minutes: 90, idleDays: 700),
        Game(30, "Current", minutes: 3000, idleDays: 1),
        Game(40, "Mystery"),
    };

    [Fact]
    public async Task ClearHistoryCommand_ShouldForgetEveryCopyOfTheDraws()
    {
        using var fixture = await OpenAsync(Game(1, "Alder"));
        await fixture.DrawAsync();
        fixture.ViewModel.History.Should().ContainSingle();
        fixture.Engine.GetHistory().Should().ContainSingle();

        fixture.ViewModel.ClearHistoryCommand.Execute(null);

        fixture.ViewModel.History.Should().BeEmpty();
        fixture.Engine.GetHistory().Should().BeEmpty("the engine keeps its own copy in the settings file");
    }

    [Fact]
    public async Task DrawModes_ShouldCountTheirOwnCandidates()
    {
        using var fixture = await OpenAsync(Library());

        fixture.ViewModel.DrawModes.ToDictionary(mode => mode.Mode, mode => mode.Count).Should().Equal(new Dictionary<DrawMode, int>
        {
            [DrawMode.Surprise] = 4, [DrawMode.Curated] = 4, [DrawMode.NeverPlayed] = 1, [DrawMode.SecondChance] = 1,
            [DrawMode.Continue] = 1, [DrawMode.Acclaimed] = 1, [DrawMode.QuickSession] = 0
        });
        fixture.Mode(DrawMode.Surprise).IsSelected.Should().BeTrue();
        fixture.Mode(DrawMode.NeverPlayed).AccessibleName.Should().Be("Never opened, 1 game");
    }

    [Theory]
    [InlineData(DrawMode.NeverPlayed, "Untouched")]
    [InlineData(DrawMode.SecondChance, "Abandoned")]
    [InlineData(DrawMode.Continue, "Current")]
    [InlineData(DrawMode.Acclaimed, "Untouched")]
    public async Task DrawCommand_ShouldOnlyPickGamesOfTheSelectedMode(DrawMode mode, string expected)
    {
        using var fixture = await OpenAsync(Library());

        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(mode));
        fixture.Titles().Should().HaveCount(4, "a mode narrows the draw, not the library");
        for (var draw = 0; draw < 5; draw++)
        {
            await fixture.DrawAsync();
            fixture.ViewModel.SelectedGame.Title.Should().Be(expected);
        }

        fixture.ViewModel.DrawSummary.Should().Be("Drawn from 1 game.");
        fixture.Engine.GetPreferences().DrawMode.Should().Be(mode, "the choice is remembered");
    }

    [Fact]
    public async Task DrawCommand_ShouldExplainWhyAModeIsEmpty()
    {
        using var fixture = await OpenAsync(Library());

        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.QuickSession));

        fixture.ViewModel.DrawCommand.CanExecute(null).Should().BeFalse();
        fixture.ViewModel.IsDrawModeEmpty.Should().BeTrue();
        fixture.ViewModel.DrawModeDescription.Should().Be("No game fits this mode and the current filters.");
        fixture.ViewModel.HasNoMatches.Should().BeFalse("the library still has games to show");

        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Surprise));
        fixture.ViewModel.DrawCommand.CanExecute(null).Should().BeTrue();
        fixture.ViewModel.IsDrawModeEmpty.Should().BeFalse();
    }

    [Fact]
    public async Task DrawModeDescription_ShouldNotBlameTheFiltersForMissingStoreData()
    {
        const string missing = "Reviews and genres from the store are missing. Open Steam on this computer, then sync.";
        using var fixture = await OpenAsync(Game(10, "Untouched", minutes: 0), Game(20, "Mystery"));

        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Acclaimed));
        fixture.ViewModel.DrawModeDescription.Should().Be(missing);
        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.QuickSession));
        fixture.ViewModel.DrawModeDescription.Should().Be(missing);
        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Continue));
        fixture.ViewModel.DrawModeDescription.Should().Be("No game fits this mode and the current filters.", "playtime comes from the profile");
    }

    [Fact]
    public async Task DrawCommand_ShouldFavorBetterFitsAndTellTheOddsInCuratedMode()
    {
        using var fixture = await OpenAsync(
            Game(10, "Wanted gem", minutes: 0, reviews: 97), Game(20, "Worn out", minutes: 60_000, idleDays: 2, reviews: 40));
        fixture.ViewModel.AvoidRepeats = false;
        fixture.ViewModel.SetBacklogStatus(fixture.Card(10), BacklogStatus.WantToPlay);
        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Curated));

        var gems = 0;
        for (var draw = 0; draw < 40; draw++)
        {
            await fixture.DrawAsync();
            fixture.ViewModel.DrawSummary.Should().StartWith("Drawn from 2 games, with a ").And.EndWith("% chance.");
            if (fixture.ViewModel.SelectedGame.Title == "Wanted gem") gems++;
        }

        gems.Should().BeGreaterThan(30, "the gem weighs dozens of times more");
    }

    [Fact]
    public async Task DrawSummary_ShouldOnlyDescribeTheDrawnGame()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.DrawSummary.Should().BeEmpty("nothing was drawn yet");

        await fixture.DrawAsync();
        fixture.ViewModel.DrawSummary.Should().Be("Drawn from 4 games.");
        var other = fixture.ViewModel.VisibleGames.First(card => card.Title != fixture.ViewModel.SelectedGame.Title);
        fixture.ViewModel.SelectGameCommand.Execute(other);

        fixture.ViewModel.DrawSummary.Should().BeEmpty();
        fixture.Toasts.Titles.Should().ContainSingle("opening a game is not a draw");
    }

    [Fact]
    public async Task SelectionReasons_ShouldReflectActivityAndStatus()
    {
        using var fixture = await OpenAsync(Library());

        fixture.ViewModel.SelectGameCommand.Execute(fixture.Card(10));
        fixture.ViewModel.SelectionReasons.Should().Equal("Never opened", "Acclaimed: 97% positive reviews");
        fixture.ViewModel.SetBacklogStatusCommand.Execute("WantToPlay");
        fixture.ViewModel.SelectionReasons.Should().StartWith("You said you want to play it");

        fixture.ViewModel.SelectGameCommand.Execute(fixture.Card(40));
        fixture.ViewModel.HasSelectionReasons.Should().BeFalse("the app must not make reasons up");
    }

    [Fact]
    public async Task AvoidRepeats_ShouldStartOverOnlyForTheCurrentMode()
    {
        using var fixture = await OpenAsync(Game(1, "A", minutes: 0), Game(2, "B", minutes: 0), Game(3, "C", minutes: 600, idleDays: 1));
        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.NeverPlayed));

        var titles = new List<string>();
        for (var draw = 0; draw < 4; draw++)
        {
            await fixture.DrawAsync();
            titles.Add(fixture.ViewModel.SelectedGame.Title);
        }

        titles.Take(2).Should().BeEquivalentTo("A", "B");
        titles.Skip(2).Should().BeEquivalentTo("A", "B");
        fixture.ViewModel.SelectDrawModeCommand.Execute(fixture.Mode(DrawMode.Surprise));
        await fixture.DrawAsync();
        fixture.ViewModel.SelectedGame.Title.Should().Be("C", "it is the only game not seen yet");
    }

    [Fact]
    public async Task Suggestions_ShouldRotateDailyAndStayPutWhenOneIsSettled()
    {
        var games = Enumerable.Range(1, 60).Select(id => Game((uint)id, $"Game {id:D2}", minutes: 0)).ToArray();
        using var fixture = await OpenAsync(games);

        var today = fixture.ViewModel.Suggestions.Select(card => card.Title).ToArray();
        today.Should().HaveCount(3).And.NotContain(fixture.ViewModel.SelectedGame.Title);
        fixture.ViewModel.SetBacklogStatus(fixture.ViewModel.Suggestions[0], BacklogStatus.Hidden);
        fixture.ViewModel.Suggestions.Select(card => card.Title).Take(2).Should().Equal(today.Skip(1));
        fixture.ViewModel.Suggestions[0].Highlight.Should().Be("Never opened");

        fixture.Clock.Current = Now.AddDays(1);
        fixture.ViewModel.SearchText = "game 0";
        fixture.ViewModel.SearchText = "";
        fixture.ViewModel.Suggestions.Select(card => card.Title).Should().NotEqual(today);
    }

    [Fact]
    public async Task Reveal_ShouldBuildSuspenseWithoutChangingTheResult()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.IsMotionAllowed = true;
        var titles = Watch(fixture.ViewModel, nameof(MainViewModel.RevealTitle), () => fixture.ViewModel.RevealTitle);
        var selections = Watch(fixture.ViewModel, nameof(MainViewModel.SelectedGame), () => fixture.ViewModel.SelectedGame.Title);

        await fixture.DrawAsync();

        titles.Should().HaveCountGreaterThan(3);
        titles[^1].Should().Be(fixture.ViewModel.SelectedGame.Title, "the reel stops at the winner");
        titles.Should().OnlyContain(title => Library().Any(game => game.Title == title));
        selections.Should().ContainSingle("the hero only changes at the end");
        fixture.ViewModel.IsRevealing.Should().BeFalse();
    }

    [Theory]
    [InlineData(false, true)]
    [InlineData(true, false)]
    public async Task Reveal_ShouldRespectTheSystemAndTheUser(bool motionAllowed, bool wanted)
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.IsMotionAllowed = motionAllowed;
        fixture.ViewModel.RevealAnimation = wanted;
        var titles = Watch(fixture.ViewModel, nameof(MainViewModel.RevealTitle), () => fixture.ViewModel.RevealTitle);

        await fixture.DrawAsync();

        titles.Should().BeEmpty();
        fixture.ViewModel.HasDrawSummary.Should().BeTrue();
        fixture.Preferences.Current.RevealAnimation.Should().Be(wanted);
    }

    [Fact]
    public async Task Reveal_ShouldSurviveALibraryUpdateInTheMiddle()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.IsMotionAllowed = true;
        fixture.ViewModel.DrawCommand.Execute(null);
        await WaitUntilAsync(() => fixture.ViewModel.IsRevealing);

        await fixture.RefreshAsync(Library().Append(Game(50, "Just bought", minutes: 0)).ToArray());
        await WaitUntilAsync(() => !fixture.ViewModel.IsDrawing);

        fixture.ViewModel.DrawSummary.Should().Be("Drawn from 4 games.");
        fixture.ViewModel.History.Should().ContainSingle(row => row.Title == fixture.ViewModel.SelectedGame.Title);
        fixture.ViewModel.StatusMessage.Should().Be("Drawn game: " + fixture.ViewModel.SelectedGame.Title);
    }

    [Fact]
    public async Task Reveal_ShouldDropAWinnerThatNoLongerFitsTheFilters()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.IsMotionAllowed = true;
        fixture.ViewModel.DrawCommand.Execute(null);
        await WaitUntilAsync(() => fixture.ViewModel.IsRevealing);

        fixture.ViewModel.SearchText = "no such game";
        await WaitUntilAsync(() => !fixture.ViewModel.IsDrawing);

        fixture.ViewModel.HasSelection.Should().BeFalse();
        fixture.ViewModel.History.Should().ContainSingle("the draw did happen");
    }

    [Fact]
    public async Task SteamCommands_ShouldOpenTheStoreAndTheClientLibrary()
    {
        using var fixture = await OpenAsync(Game(620, "Portal 2"));

        fixture.ViewModel.OpenStoreCommand.CanExecute(null).Should().BeTrue();
        fixture.ViewModel.OpenStoreCommand.Execute(null);
        fixture.ViewModel.OpenInSteamCommand.Execute(null);

        fixture.StartedUris.Should().Equal("steam://store/620", "steam://nav/games/details/620");
        fixture.ViewModel.SearchText = "no such game";
        fixture.ViewModel.OpenStoreCommand.CanExecute(null).Should().BeFalse();
    }

    [Fact]
    public async Task Facts_ShouldFollowTheLanguageAndSkipMissingData()
    {
        using var fixture = await OpenAsync(Game(10, "Untouched", minutes: 0, reviews: 97, genres: new[] { 1 }), Game(40, "Mystery"));
        fixture.ViewModel.SelectGameCommand.Execute(fixture.Card(10));

        fixture.ViewModel.SelectedGame.Facts.Should().Equal(
            new GameFact("Playtime", "Never opened"), new GameFact("Reviews", "97% positive"), new GameFact("Genres", "Action"));
        await fixture.ChangeLanguageAsync("pt-BR");
        fixture.ViewModel.SelectedGame.Facts.Should().Equal(
            new GameFact("Tempo de jogo", "Nunca aberto"), new GameFact("Avaliações", "97% positivas"), new GameFact("Gêneros", "Ação"));
        fixture.Preferences.Current.Language.Should().Be("pt-BR");

        fixture.ViewModel.SelectGameCommand.Execute(fixture.Card(40));
        fixture.ViewModel.SelectedGame.HasFacts.Should().BeFalse();
    }

    [Fact]
    public async Task SortChoices_ShouldReorderTheLibraryAndBeRemembered()
    {
        var preferences = new UserPreferencesStore();
        using (var fixture = new WorkspaceFixture(Library(), "en-US", preferences))
        {
            await fixture.ViewModel.InitializeAsync();
            fixture.Titles().Should().Equal("Abandoned", "Current", "Mystery", "Untouched");
            fixture.ViewModel.SortChoices.Selected = fixture.ViewModel.SortChoices.Options.Single(choice => choice.Value == LibrarySort.MostPlayed);
            fixture.Titles().Should().Equal("Current", "Abandoned", "Untouched", "Mystery");
        }

        using var reopened = new WorkspaceFixture(Library(), "pt-BR", preferences);
        await reopened.ViewModel.InitializeAsync();
        reopened.ViewModel.SortChoices.Selected!.Label.Should().Be("Mais jogados");
        reopened.Titles()[0].Should().Be("Current");
    }

    [Fact]
    public async Task Search_ShouldShowMatchingNamesBeforeMatchingDetails()
    {
        using var fixture = await OpenAsync(
            Game(1, "A Quiet Place", developer: "Valve"), Game(2, "Steam Valve Simulator"), Game(3, "Unrelated"));

        fixture.ViewModel.SearchText = "valve";

        fixture.Titles().Should().Equal("Steam Valve Simulator", "A Quiet Place");
    }

    [Fact]
    public async Task SetBacklogStatus_ShouldClassifyACardWithoutSelectingIt()
    {
        using var fixture = await OpenAsync(Library());
        fixture.ViewModel.SelectGameCommand.Execute(fixture.Card(10));
        var card = fixture.Card(20);

        fixture.ViewModel.SetBacklogStatus(card, BacklogStatus.Playing);

        fixture.ViewModel.SelectedGame.Title.Should().Be("Untouched");
        fixture.Card(20).BacklogLabel.Should().Be("Playing");
        fixture.Backlog.GetStatus("local", 20).Should().Be(BacklogStatus.Playing);
        fixture.ViewModel.UndoBacklogCommand.Execute(null);
        fixture.Backlog.GetStatus("local", 20).Should().Be(BacklogStatus.None);
        fixture.Card(20).Status.Should().Be(BacklogStatus.None);
    }

    [Fact]
    public async Task History_ShouldTellWhichDrawsWerePlayed()
    {
        using var fixture = await OpenAsync(Game(10, "Drawn", minutes: 0));
        await fixture.DrawAsync();
        fixture.ViewModel.History.Single().Outcome.Should().Be("Still waiting");

        await fixture.RefreshAsync(Game(10, "Drawn", minutes: 30) with { LastPlayed = DateTimeOffset.UtcNow.AddMinutes(5) });

        fixture.ViewModel.History.Single().WasPlayed.Should().BeTrue();
        fixture.ViewModel.History.Single().Outcome.Should().Be("Played after the draw");
    }

    private static List<string> Watch(INotifyPropertyChanged source, string property, Func<string> read)
    {
        var values = new List<string>();
        source.PropertyChanged += (_, change) => { if (change.PropertyName == property) values.Add(read()); };
        return values;
    }
}
