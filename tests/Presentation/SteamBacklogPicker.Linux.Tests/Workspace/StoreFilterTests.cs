using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Store;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class StoreFilterTests
{
    private static GameEntry[] Library() => new[]
    {
        Game(1, "Action RPG", minutes: 30, idleDays: 9, reviews: 92, genres: new[] { 1, 3 }, tags: new[] { 122, 1716 }),
        Game(2, "Shooter", minutes: 0, reviews: 75, genres: new[] { 1 }, tags: new[] { 1716 }),
        Game(3, "No data"),
    };

    [Fact]
    public async Task TermChoices_ShouldListGenresAndTagsOfTheLibraryWithCounts()
    {
        using var fixture = await OpenAsync(Library());

        fixture.ViewModel.Preferences.TermChoices.Options.Select(option => option.Label)
            .Should().Equal("All", "Action (2)", "RPG (1)", "Roguelike (2)");
        fixture.ViewModel.Preferences.TermChoices.Options.Should().ContainSingle(option => option.Label.StartsWith("RPG"),
            "the RPG tag would only repeat the RPG genre");
    }

    [Fact]
    public async Task EmptyPage_ShouldOfferTheActionThatHelps()
    {
        using var fixture = await OpenAsync();
        fixture.ViewModel.HasNoMatches.Should().BeTrue();
        fixture.ViewModel.EmptyActionLabel.Should().Be("Sync now", "there is nothing to filter yet");

        fixture.Library.Games = Library();
        fixture.ViewModel.EmptyActionCommand.Execute(null);
        await WaitUntilAsync(() => !fixture.ViewModel.IsRefreshing);
        fixture.Titles().Should().HaveCount(3);

        fixture.ViewModel.SearchText = "nothing like it";
        fixture.ViewModel.HasNoMatches.Should().BeTrue();
        fixture.ViewModel.EmptyActionLabel.Should().Be("Clear filters");
        fixture.ViewModel.EmptyActionCommand.Execute(null);
        fixture.Titles().Should().HaveCount(3);
    }

    [Fact]
    public async Task Choices_ShouldNarrowTheLibraryAndCountAsAdvancedFilters()
    {
        using var fixture = await OpenAsync(Library());
        var preferences = fixture.ViewModel.Preferences;

        Choose(preferences.TermChoices, StoreTerm.Genre(1));
        fixture.Titles().Should().Equal("Action RPG", "Shooter");
        Choose(preferences.ReviewChoices, 90);
        fixture.Titles().Should().Equal("Action RPG");
        Choose(preferences.PlaytimeChoices, PlaytimeBand.NeverPlayed);
        fixture.Titles().Should().BeEmpty();
        fixture.ViewModel.AdvancedFilterCount.Should().Be(3);
        preferences.ReviewChoices.Selected!.Label.Should().Be("90% positive or more");

        Choose(preferences.TermChoices, StoreTerm.Tag(1716));
        fixture.Engine.GetPreferences().Filters.RequiredGenreId.Should().BeNull("a tag replaces the genre");
        fixture.ViewModel.ResetFiltersCommand.Execute(null);
        fixture.ViewModel.AdvancedFilterCount.Should().Be(0);
        fixture.Titles().Should().HaveCount(3);
        preferences.TermChoices.Selected!.Value.Should().Be(default(StoreTerm));
        preferences.PlaytimeChoices.Selected!.Value.Should().BeNull();
    }

    [Fact]
    public async Task Choices_ShouldKeepTheSelectionWhenTheLanguageChanges()
    {
        using var fixture = await OpenAsync(Library());
        var preferences = fixture.ViewModel.Preferences;
        Choose(preferences.TermChoices, StoreTerm.Genre(1));
        Choose(preferences.PlaytimeChoices, PlaytimeBand.UnderOneHour);
        preferences.RequireInterfaceLanguage = true;
        fixture.Engine.GetPreferences().Filters.RequiredLanguage.Should().Be("english");

        await fixture.ChangeLanguageAsync("pt-BR");

        preferences.TermChoices.Selected.Should().Be(new Choice<StoreTerm>(StoreTerm.Genre(1), "Ação (2)"));
        preferences.PlaytimeChoices.Selected!.Label.Should().Be("Menos de 1 h");
        fixture.Engine.GetPreferences().Filters.RequiredLanguage.Should().Be("brazilian", "the option follows the interface language");
    }

    [Fact]
    public async Task BacklogFilterChoices_ShouldFollowEveryWayToChangeTheFilter()
    {
        using var fixture = await OpenAsync(Library());
        var viewModel = fixture.ViewModel;
        viewModel.BacklogFilterChoices.Selected!.Value.Should().Be("active");
        viewModel.BacklogFilterChoices.Options.Should().OnlyHaveUniqueItems().And.HaveCount(7);

        Choose(viewModel.BacklogFilterChoices, "completed");
        viewModel.BacklogFilter.Should().Be("completed");
        fixture.Titles().Should().BeEmpty();

        await fixture.ChangeLanguageAsync("pt-BR");
        viewModel.BacklogFilter.Should().Be("completed", "new labels do not mean a new choice");
        viewModel.BacklogFilterChoices.Selected!.Label.Should().Be("Concluído");

        viewModel.SetBacklogFilterCommand.Execute("want");
        viewModel.BacklogFilterChoices.Selected!.Value.Should().Be("want");
        viewModel.ResetFiltersCommand.Execute(null);
        viewModel.BacklogFilterChoices.Selected!.Value.Should().Be("active");
        fixture.Titles().Should().HaveCount(3);
        viewModel.NavigateCommand.Execute("insights");
        viewModel.OpenInsightCommand.Execute(viewModel.Insights!.PlaytimeBars[0]);
        viewModel.BacklogFilterChoices.Selected!.Value.Should().Be("all", "the report counts games of every status");
    }

    [Fact]
    public async Task TermChoices_ShouldKeepAnActiveFilterThatLeftTheLibrary()
    {
        using var fixture = await OpenAsync(Library());
        Choose(fixture.ViewModel.Preferences.TermChoices, StoreTerm.Genre(3));

        await fixture.RefreshAsync(Game(2, "Shooter", genres: new[] { 1 }));

        fixture.ViewModel.Preferences.TermChoices.Selected!.Label.Should().Be("RPG (0)");
        fixture.ViewModel.VisibleGames.Should().BeEmpty("hiding an active filter would be worse than an empty list");
    }

    [Fact]
    public void Preferences_ShouldShowAHandWrittenReviewLimit()
    {
        var directory = Directory.CreateTempSubdirectory("sbp-filters-").FullName;
        try
        {
            var engine = new SelectionEngine(Path.Combine(directory, "settings.json"));
            engine.UpdatePreferences(new SelectionPreferences { Filters = new SelectionFilters { MinimumReviewPercentage = 85, RequiredTagId = 987654 } });
            var localization = new LocalizationService();
            localization.SetLanguage("en-US");

            using var preferences = new SelectionPreferencesViewModel(engine, localization);

            preferences.ReviewChoices.Selected!.Value.Should().Be(85);
            preferences.ReviewChoices.Options.Select(option => option.Value).Should().Equal(null, 70, 80, 85, 90, 95);
            preferences.TermChoices.Selected!.Label.Should().Be("987654 (0)");
        }
        finally { Directory.Delete(directory, recursive: true); }
    }

    [Fact]
    public void ChoiceList_ShouldIgnoreTheTemporaryNullOfARebuild()
    {
        var chosen = 0;
        var list = new ChoiceList<int>(_ => chosen++);
        list.Replace(new[] { new Choice<int>(1, "One"), new Choice<int>(2, "Two") }, 2);

        list.Selected = null;
        list.Selected!.Value.Should().Be(2);
        list.Replace(new[] { new Choice<int>(1, "Um"), new Choice<int>(2, "Dois") }, 2);
        list.Selected.ToString().Should().Be("Dois");
        list.Select(1);
        chosen.Should().Be(0, "none of these came from the user");
        list.Selected = list.Options[1];
        chosen.Should().Be(1);
    }

    private static void Choose<T>(ChoiceList<T> choices, T value)
        => choices.Selected = choices.Options.Single(option => Equals(option.Value, value));
}
