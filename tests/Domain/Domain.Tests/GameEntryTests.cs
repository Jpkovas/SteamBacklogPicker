using System;
using System.Text.Json;
using Domain;
using FluentAssertions;
using Xunit;

namespace Domain.Tests;

public sealed class GameEntryTests
{
    [Fact]
    public void PlayState_ShouldStayUnknownWithoutActivityRecords()
    {
        new GameEntry().PlayState.Should().Be(PlayState.Unknown);
        new GameEntry { RecentPlaytime = TimeSpan.FromMinutes(5) }.PlayState.Should().Be(PlayState.Unknown);
    }

    [Fact]
    public void PlayState_ShouldTellNeverPlayedApartFromPlayed()
    {
        new GameEntry { Playtime = TimeSpan.Zero }.PlayState.Should().Be(PlayState.NeverPlayed);
        new GameEntry { Playtime = TimeSpan.FromMinutes(1) }.PlayState.Should().Be(PlayState.Played);
        // Opened and closed within the first minute: Steam keeps the date but no playtime.
        new GameEntry { Playtime = TimeSpan.Zero, LastPlayed = DateTimeOffset.UnixEpoch.AddYears(50) }
            .PlayState.Should().Be(PlayState.Played);
        new GameEntry { LastPlayed = DateTimeOffset.UnixEpoch.AddYears(50) }.PlayState.Should().Be(PlayState.Played);
    }

    [Theory]
    [InlineData(0, PlaytimeBand.NeverPlayed)]
    [InlineData(1, PlaytimeBand.UnderOneHour)]
    [InlineData(59, PlaytimeBand.UnderOneHour)]
    [InlineData(60, PlaytimeBand.OneToFiveHours)]
    [InlineData(299, PlaytimeBand.OneToFiveHours)]
    [InlineData(300, PlaytimeBand.FiveToTwentyHours)]
    [InlineData(1200, PlaytimeBand.TwentyToHundredHours)]
    [InlineData(5999, PlaytimeBand.TwentyToHundredHours)]
    [InlineData(6000, PlaytimeBand.OverHundredHours)]
    public void PlaytimeBandsOf_ShouldPlaceEveryBoundaryInOneBand(int minutes, PlaytimeBand expected)
        => PlaytimeBands.Of(new GameEntry { Playtime = TimeSpan.FromMinutes(minutes) }).Should().Be(expected);

    [Fact]
    public void PlaytimeBandsOf_ShouldNotGuessWhenPlaytimeIsUnknown()
    {
        PlaytimeBands.Of(new GameEntry()).Should().BeNull();
        PlaytimeBands.Of(new GameEntry { LastPlayed = DateTimeOffset.UnixEpoch.AddYears(50) }).Should().BeNull();
    }

    [Fact]
    public void Metadata_ShouldCompareByContent()
    {
        GameMetadata Create() => new()
        {
            GenreIds = new[] { 1, 25 }, StoreTagIds = new[] { 1716 }, Languages = new[] { "english" },
            ReviewPercentage = 97, ReviewScore = 9, MetacriticScore = 90, Developer = "Studio",
            ReleaseDate = DateTimeOffset.UnixEpoch, ControllerSupport = ControllerSupport.Full
        };

        Create().Should().Be(Create());
        Create().GetHashCode().Should().Be(Create().GetHashCode());
        Create().Should().NotBe(Create() with { GenreIds = new[] { 25, 1 } });
        Create().Should().NotBe(Create() with { StoreTagIds = new[] { 1716, 9 } });
        Create().Should().NotBe(Create() with { Languages = new[] { "brazilian" } });
        Create().Should().NotBe(Create() with { ReviewPercentage = 96 });
        new GameEntry { Metadata = Create() }.Should().Be(new GameEntry { Metadata = Create() });
    }

    [Fact]
    public void Serialization_ShouldKeepActivityAndMetadataAndTolerateNulls()
    {
        var game = new GameEntry
        {
            Id = GameIdentifier.ForSteam(10), Title = "Saved", Playtime = TimeSpan.FromMinutes(754),
            RecentPlaytime = TimeSpan.FromMinutes(30), Achievements = new AchievementProgress(3, 12),
            Metadata = new GameMetadata { GenreIds = new[] { 3 }, ReviewPercentage = 88 }
        };

        var json = JsonSerializer.Serialize(game);
        var restored = JsonSerializer.Deserialize<GameEntry>(json)!;

        json.Should().NotContain("PlayState");
        restored.Playtime.Should().Be(game.Playtime);
        restored.RecentPlaytime.Should().Be(game.RecentPlaytime);
        restored.Achievements.Should().Be(game.Achievements);
        restored.Metadata.Should().Be(game.Metadata);

        // Snapshots written by older versions have no such fields, and a damaged one may hold nulls.
        JsonSerializer.Deserialize<GameEntry>("""{"Title":"Old"}""")!.Metadata.Should().Be(GameMetadata.Empty);
        JsonSerializer.Deserialize<GameEntry>("""{"Metadata":null}""")!.Metadata.Should().Be(GameMetadata.Empty);
        JsonSerializer.Deserialize<GameEntry>("""{"Metadata":{"GenreIds":null,"Languages":null}}""")!
            .Metadata.GenreIds.Should().BeEmpty();
    }

    [Theory]
    [InlineData(0, 0, 0d, false)]
    [InlineData(1, 4, 0.25d, false)]
    [InlineData(4, 4, 1d, true)]
    [InlineData(9, 4, 1d, true)]
    public void AchievementProgress_ShouldKeepRatioWithinBounds(int unlocked, int total, double ratio, bool complete)
    {
        var progress = new AchievementProgress(unlocked, total);

        progress.Ratio.Should().Be(ratio);
        progress.IsComplete.Should().Be(complete);
    }
}
