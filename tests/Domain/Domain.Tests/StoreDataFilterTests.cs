using System;
using System.IO;
using System.Linq;
using Domain;
using Domain.Selection;
using FluentAssertions;
using Xunit;

namespace Domain.Tests;

public sealed class StoreDataFilterTests : IDisposable
{
    private readonly string _settingsPath = Path.Combine(Path.GetTempPath(), "sbp-store-filter-" + Guid.NewGuid().ToString("N"), "settings.json");

    public static TheoryData<string, SelectionFilters, uint[]> Filters => new()
    {
        { "none", new SelectionFilters(), new uint[] { 1, 2, 3 } },
        { "never played", new SelectionFilters { Playtime = PlaytimeBand.NeverPlayed }, new uint[] { 1 } },
        { "playtime band", new SelectionFilters { Playtime = PlaytimeBand.FiveToTwentyHours }, new uint[] { 2 } },
        { "genre", new SelectionFilters { RequiredGenreId = 3 }, new uint[] { 1 } },
        { "tag", new SelectionFilters { RequiredTagId = 1716 }, new uint[] { 2 } },
        { "reviews", new SelectionFilters { MinimumReviewPercentage = 90 }, new uint[] { 1 } },
        { "language", new SelectionFilters { RequiredLanguage = "Brazilian" }, new uint[] { 1 } },
        { "controller", new SelectionFilters { RequireControllerSupport = true }, new uint[] { 2 } },
        { "single player", new SelectionFilters { Players = PlayerMode.SinglePlayer }, new uint[] { 1 } },
        { "couch", new SelectionFilters { Players = PlayerMode.LocalMultiplayer }, new uint[] { 2 } },
        { "co-op", new SelectionFilters { Players = PlayerMode.Cooperative }, new uint[] { 2 } },
        { "combined", new SelectionFilters { RequiredGenreId = 3, RequireControllerSupport = true }, Array.Empty<uint>() },
    };

    [Theory]
    [MemberData(nameof(Filters))]
    public void FilterGames_ShouldApplyStoreAndActivityFilters(string scenario, SelectionFilters filters, uint[] expected)
    {
        var engine = new SelectionEngine(_settingsPath);
        engine.UpdatePreferences(new SelectionPreferences { Filters = filters });

        engine.FilterGames(Library()).Select(game => game.SteamAppId!.Value).Should().Equal(expected, scenario);
    }

    [Theory]
    [InlineData(PlayerMode.OnlineMultiplayer, new[] { 1 }, true)]
    [InlineData(PlayerMode.OnlineMultiplayer, new[] { 1, 24 }, false)]
    [InlineData(PlayerMode.OnlineMultiplayer, new[] { 24, 36 }, true)]
    [InlineData(PlayerMode.LocalMultiplayer, new[] { 1 }, false)]
    [InlineData(PlayerMode.LocalMultiplayer, new[] { 39 }, true)]
    [InlineData(PlayerMode.Cooperative, new[] { 36 }, false)]
    [InlineData(PlayerMode.Cooperative, new[] { 48 }, true)]
    [InlineData(PlayerMode.Any, new int[0], true)]
    [InlineData(PlayerMode.SinglePlayer, new int[0], false)]
    public void PlayerModesSupports_ShouldReadStoreCategories(PlayerMode mode, int[] categories, bool expected)
        => PlayerModes.Supports(new GameEntry { StoreCategoryIds = categories }, mode).Should().Be(expected);

    [Fact]
    public void Preferences_ShouldPersistNewFiltersAndDrawMode()
    {
        new SelectionEngine(_settingsPath).UpdatePreferences(new SelectionPreferences
        {
            DrawMode = DrawMode.SecondChance,
            Filters = new SelectionFilters
            {
                Playtime = PlaytimeBand.OneToFiveHours, Players = PlayerMode.Cooperative, RequiredGenreId = 25,
                RequiredTagId = 1716, MinimumReviewPercentage = 80, RequiredLanguage = " Brazilian ", RequireControllerSupport = true
            }
        });

        var restored = new SelectionEngine(_settingsPath).GetPreferences();

        restored.DrawMode.Should().Be(DrawMode.SecondChance);
        restored.Filters.Playtime.Should().Be(PlaytimeBand.OneToFiveHours);
        restored.Filters.Players.Should().Be(PlayerMode.Cooperative);
        restored.Filters.RequiredGenreId.Should().Be(25);
        restored.Filters.RequiredTagId.Should().Be(1716);
        restored.Filters.MinimumReviewPercentage.Should().Be(80);
        restored.Filters.RequiredLanguage.Should().Be("brazilian");
        restored.Filters.RequireControllerSupport.Should().BeTrue();
    }

    [Fact]
    public void Preferences_ShouldDiscardImpossibleValuesFromDisk()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(_settingsPath)!);
        File.WriteAllText(_settingsPath, """
            {"Preferences":{"DrawMode":99,"Filters":{"Playtime":42,"Players":-1,"RequiredGenreId":0,"RequiredTagId":-5,
            "MinimumReviewPercentage":250,"RequiredLanguage":"  "}}}
            """);

        var engine = new SelectionEngine(_settingsPath);
        var preferences = engine.GetPreferences();

        preferences.DrawMode.Should().Be(DrawMode.Surprise);
        preferences.Filters.Playtime.Should().BeNull();
        preferences.Filters.Players.Should().Be(PlayerMode.Any);
        preferences.Filters.RequiredGenreId.Should().BeNull();
        preferences.Filters.RequiredTagId.Should().BeNull();
        preferences.Filters.MinimumReviewPercentage.Should().BeNull();
        preferences.Filters.RequiredLanguage.Should().BeNull();
        engine.FilterGames(Library()).Should().HaveCount(3);
    }

    [Fact]
    public void PickNext_ShouldFollowCustomWeights()
    {
        var engine = new SelectionEngine(_settingsPath);
        engine.UpdatePreferences(new SelectionPreferences { Seed = 11, HistoryLimit = 0 });

        var picks = Enumerable.Range(0, 300)
            .Select(_ => engine.PickNext(Library(), game => game.SteamAppId switch { 1u => 8, 2u => 2, _ => 0 }).SteamAppId)
            .ToArray();

        picks.Should().NotContain(3u, "a zero weight must never win");
        picks.Count(id => id == 1u).Should().BeInRange(210, 270);
    }

    [Fact]
    public void PickNext_ShouldFallBackToEqualChancesWhenWeightsAreUseless()
    {
        var engine = new SelectionEngine(_settingsPath);

        engine.PickNext(Library(), _ => 0).Should().NotBeNull();
        engine.PickNext(Library(), _ => double.PositiveInfinity).Should().NotBeNull();
        engine.PickNext(Library(), _ => -3).Should().NotBeNull();
    }

    [Fact]
    public void PickNext_ShouldKeepSeededSequenceWhenWeightsAreEqual()
    {
        uint?[] Draw(Func<SelectionEngine, GameEntry> pick, string suffix)
        {
            var engine = new SelectionEngine(_settingsPath + suffix);
            engine.UpdatePreferences(new SelectionPreferences { Seed = 42 });
            return Enumerable.Range(0, 12).Select(_ => pick(engine).SteamAppId).ToArray();
        }

        Draw(engine => engine.PickNext(Library(), _ => 1), "a").Should().Equal(Draw(engine => engine.PickNext(Library()), "b"));
    }

    [Fact]
    public void RecordSelection_ShouldRegisterHistoryWithoutConsumingRandomness()
    {
        var engine = new SelectionEngine(_settingsPath);
        engine.UpdatePreferences(new SelectionPreferences { Seed = 42, Filters = new SelectionFilters { RequireInstalled = true } });
        var champion = Library()[2] with { InstallState = InstallState.Available };

        engine.RecordSelection(champion);

        engine.GetHistory().Should().ContainSingle(entry => entry.Id == champion.Id);
        File.ReadAllText(_settingsPath).Should().Contain("\"RandomPosition\": 0");
    }

    public void Dispose()
    {
        var directory = Path.GetDirectoryName(_settingsPath)!;
        if (Directory.Exists(directory)) Directory.Delete(directory, recursive: true);
    }

    private static GameEntry[] Library() => new[]
    {
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(1), Title = "Untouched RPG", InstallState = InstallState.Installed, Playtime = TimeSpan.Zero,
            StoreCategoryIds = new[] { 2 },
            Metadata = new GameMetadata { GenreIds = new[] { 3 }, ReviewPercentage = 95, Languages = new[] { "english", "brazilian" } }
        },
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(2), Title = "Couch Roguelike", InstallState = InstallState.Installed, Playtime = TimeSpan.FromHours(8),
            StoreCategoryIds = new[] { 9, 24, 39 },
            Metadata = new GameMetadata
            {
                GenreIds = new[] { 1 }, StoreTagIds = new[] { 1716 }, ReviewPercentage = 80, Languages = new[] { "english" },
                ControllerSupport = ControllerSupport.Partial
            }
        },
        new GameEntry { Id = GameIdentifier.ForSteam(3), Title = "No data", InstallState = InstallState.Installed }
    };
}
