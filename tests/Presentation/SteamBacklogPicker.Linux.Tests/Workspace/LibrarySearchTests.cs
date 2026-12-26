using System;
using System.Collections.Generic;
using System.Linq;
using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Store;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class LibrarySearchTests
{
    private readonly LibrarySearchIndex _index = new(StoreVocabulary.Default);

    [Theory]
    [InlineData("pokemon", "Pokémon Stadium")]
    [InlineData("POKÉMON stad", "Pokémon Stadium")]
    [InlineData("stadium pokemon", "Pokémon Stadium")]
    [InlineData("assassin's creed", "Assassin’s Creed® Unity")]
    [InlineData("assassins", "Assassin’s Creed® Unity")]
    [InlineData("stalker", "S.T.A.L.K.E.R.: Shadow of Chernobyl")]
    [InlineData("s.t.a.l.k.e.r.", "S.T.A.L.K.E.R.: Shadow of Chernobyl")]
    [InlineData("half life", "Half-Life 2")]
    [InlineData("half-life", "Half-Life 2")]
    [InlineData("itcher", "The Witcher 3")]
    public void Match_ShouldForgiveAccentsCaseAndPunctuationInTitles(string query, string title)
        => Match(Game(1, title), query).Should().Be(SearchMatch.Identity);

    [Fact]
    public void Match_ShouldFindTheAppId()
    {
        Match(Game(1091500, "Cyberpunk 2077"), "1091500").Should().Be(SearchMatch.Identity);
        Match(Game(1091500, "Cyberpunk 2077"), "20771091500").Should().Be(SearchMatch.None, "a word must not span the title and the identifier");
    }

    [Fact]
    public void Match_ShouldFindStudiosGenresAndTagsByWordPrefix()
    {
        var game = Game(1, "Elden Ring", genres: new[] { 3 }, tags: new[] { 29482 }, developer: "FromSoftware, Inc.");

        Match(game, "fromsoft").Should().Be(SearchMatch.Details);
        Match(game, "rpg").Should().Be(SearchMatch.Details);
        Match(game, "souls").Should().Be(SearchMatch.Details);
        Match(game, "elden rpg").Should().Be(SearchMatch.Details, "one of the words only appears in the details");
        Match(game, "software").Should().Be(SearchMatch.None, "details match from the start of a word");
        Match(game, "f").Should().Be(SearchMatch.None, "a single letter would match almost everything");
    }

    [Fact]
    public void Match_ShouldNotConfuseActionWithSimulationInPortuguese()
    {
        var simulation = Game(1, "Trator", genres: new[] { 28 });
        var action = Game(2, "Tiro", genres: new[] { 1 });

        Match(simulation, "ação", "pt-BR").Should().Be(SearchMatch.None);
        Match(action, "ação", "pt-BR").Should().Be(SearchMatch.Details);
        Match(simulation, "simulacao", "pt-BR").Should().Be(SearchMatch.Details);
        Match(simulation, "simulation", "en-US").Should().Be(SearchMatch.Details, "the index follows the interface language");
    }

    [Fact]
    public void Match_ShouldNoticeNewDataForAKnownGame()
    {
        Match(Game(1, "App 1"), "portal").Should().Be(SearchMatch.None);
        Match(Game(1, "Portal"), "portal").Should().Be(SearchMatch.Identity);
        Match(Game(1, "Portal", developer: "Valve"), "valve").Should().Be(SearchMatch.Details);
    }

    [Fact]
    public void Sort_ShouldPutMissingValuesLastInEveryDirection()
    {
        var library = new[]
        {
            Game(1, "Unknown"),
            Game(2, "Never", minutes: 0),
            Game(3, "Some", minutes: 90, idleDays: 10, reviews: 70, size: 5),
            Game(4, "Lots", minutes: 9000, idleDays: 400, reviews: 95, size: 9)
        };

        Sorted(library, LibrarySort.Title).Should().Equal("Lots", "Never", "Some", "Unknown");
        Sorted(library, LibrarySort.MostPlayed).Should().Equal("Lots", "Some", "Never", "Unknown");
        Sorted(library, LibrarySort.LeastPlayed).Should().Equal("Never", "Some", "Lots", "Unknown");
        Sorted(library, LibrarySort.RecentlyPlayed).Should().Equal("Some", "Lots", "Never", "Unknown");
        Sorted(library, LibrarySort.LongestUntouched).Should().Equal("Lots", "Some", "Never", "Unknown");
        Sorted(library, LibrarySort.BestReviewed).Should().Equal("Lots", "Some", "Never", "Unknown");
        Sorted(library, LibrarySort.LargestInstall).Should().Equal("Lots", "Some", "Never", "Unknown");
        foreach (var sort in Enum.GetValues<LibrarySort>()) Sorted(library, sort).Should().HaveCount(4);
    }

    private static IEnumerable<string> Sorted(IReadOnlyList<GameEntry> library, LibrarySort sort) => LibrarySorter.Sort(library, sort).Select(game => game.Title);

    private SearchMatch Match(GameEntry game, string query, string language = "en-US")
        => _index.Match(game, LibrarySearchIndex.ParseQuery(query), language);
}
