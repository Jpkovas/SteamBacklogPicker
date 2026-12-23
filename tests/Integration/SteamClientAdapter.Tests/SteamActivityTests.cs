using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Domain;
using SteamTestUtilities.ValveFormat;
using ValveFormatParser;
using Xunit;

namespace SteamClientAdapter.Tests;

public sealed class SteamActivityTests : IDisposable
{
    private static readonly DateTimeOffset Now = new(2026, 12, 23, 12, 0, 0, TimeSpan.Zero);
    private readonly string _steamRoot = Path.Combine(Path.GetTempPath(), "SteamActivityTests", Guid.NewGuid().ToString("N"));
    private readonly SteamProfileBuilder _profile;

    public SteamActivityTests() => _profile = new SteamProfileBuilder(_steamRoot);

    [Fact]
    public void GetKnownApps_ShouldReadPlaytimeSessionsAndAchievements()
    {
        _profile.Add(
            new SteamProfileApp(10, "Played") { PlaytimeMinutes = 754, RecentMinutes = 90, LastPlayed = Now.AddDays(-2), Achievements = (7, 20) },
            new SteamProfileApp(20, "Untouched") { Achievements = (0, 12) }).Write();

        var apps = CreateFallback().GetKnownApps();

        Assert.Equal(TimeSpan.FromMinutes(754), apps[10].Playtime);
        Assert.Equal(TimeSpan.FromMinutes(90), apps[10].RecentPlaytime);
        Assert.Equal(Now.AddDays(-2), apps[10].LastPlayed);
        Assert.Equal(new AchievementProgress(7, 20), apps[10].Achievements);
        Assert.Equal(TimeSpan.Zero, apps[20].Playtime);
        Assert.Null(apps[20].LastPlayed);
        Assert.Equal(new AchievementProgress(0, 12), apps[20].Achievements);
        Assert.Equal(OwnershipType.Owned, apps[20].OwnershipType);
    }

    [Fact]
    public void GetKnownApps_ShouldKeepPlaytimeUnknownWhenTheAccountHasNoActivityAtAll()
    {
        _profile.Add(new SteamProfileApp(10, "First"), new SteamProfileApp(20, "Second")).Write();

        Assert.All(CreateFallback().GetKnownApps().Values, app => Assert.Null(app.Playtime));
    }

    [Fact]
    public void GetKnownApps_ShouldTreatTheUnknownDateSentinelAsPlayedWithoutDate()
    {
        _profile.Add(
            new SteamProfileApp(10, "Very old session") { PlaytimeMinutes = 42, LastPlayed = DateTimeOffset.FromUnixTimeSeconds(86400) },
            new SteamProfileApp(20, "No minutes either") { LastPlayed = DateTimeOffset.FromUnixTimeSeconds(86400) },
            new SteamProfileApp(30, "Untouched")).Write();

        var apps = CreateFallback().GetKnownApps();

        Assert.Equal(TimeSpan.FromMinutes(42), apps[10].Playtime);
        Assert.Null(apps[10].LastPlayed);
        Assert.Null(apps[20].Playtime);
        Assert.Null(apps[20].LastPlayed);
        Assert.Equal(TimeSpan.Zero, apps[30].Playtime);
    }

    [Fact]
    public void GetKnownApps_ShouldIgnoreStaleTwoWeekCounter()
    {
        _profile.Add(new SteamProfileApp(10, "Stale") { PlaytimeMinutes = 600, RecentMinutes = 120, LastPlayed = Now.AddDays(-15) }).Write();

        Assert.Null(CreateFallback().GetKnownApps()[10].RecentPlaytime);
    }

    [Fact]
    public void GetKnownApps_ShouldDiscardImpossibleActivityValues()
    {
        _profile.Add(new SteamProfileApp(10, "Placeholder")).Write();
        File.WriteAllText(Path.Combine(_profile.UserDirectory, "config", "localconfig.vdf"), """
            "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" {
                "10" { "LastPlayed" "-5" "Playtime" "-30" }
                "20" { "LastPlayed" "99999999999999999" "Playtime" "99999999999999999" }
                "30" { "LastPlayed" "soon" "Playtime" "a lot" }
                "0"  { "Playtime" "50" }
                "40" { "Playtime" "50" }
            } } } } }
            """);

        var apps = CreateFallback().GetKnownApps();

        Assert.Equal(TimeSpan.Zero, apps[10].Playtime);
        Assert.Equal(TimeSpan.Zero, apps[20].Playtime);
        Assert.Null(apps[20].LastPlayed);
        Assert.Equal(TimeSpan.Zero, apps[30].Playtime);
        Assert.Equal(TimeSpan.FromMinutes(50), apps[40].Playtime);
        Assert.DoesNotContain(0u, apps.Keys);
    }

    [Fact]
    public void GetKnownApps_ShouldFindPlayedAppsOutsideTheLargestAppsNode()
    {
        _profile.Add(Enumerable.Range(100, 20).Select(id => new SteamProfileApp((uint)id, "Configured " + id)).ToArray()).Write();
        var path = Path.Combine(_profile.UserDirectory, "config", "localconfig.vdf");
        File.WriteAllText(path, File.ReadAllText(path).Replace("\"apps\"\n\t\t\t\t{\n", "\"apps\"\n\t\t\t\t{\n\"7\" { \"Playtime\" \"30\" \"LastPlayed\" \"1700000000\" }\n"));

        var apps = CreateFallback().GetKnownApps();

        Assert.Equal(21, apps.Count);
        Assert.Equal(TimeSpan.FromMinutes(30), apps[7].Playtime);
    }

    [Theory]
    [InlineData("[]")]
    [InlineData("{\"mapCache\":{}}")]
    [InlineData("{\"mapCache\":[1,\"x\",[10],[10,3],[\"10\",{\"total\":1,\"unlocked\":1}],[10,{\"total\":0,\"unlocked\":0}],[10,{\"total\":\"9\",\"unlocked\":1}]]}")]
    [InlineData("{\"mapCache\":[[10,{\"total\":9")]
    public void GetKnownApps_ShouldSurviveUnexpectedAchievementFiles(string json)
    {
        _profile.Add(new SteamProfileApp(10, "Game") { PlaytimeMinutes = 5 }).Write();
        var path = Path.Combine(_profile.UserDirectory, "config", "librarycache", "achievement_progress.json");
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, json);

        var app = CreateFallback().GetKnownApps()[10];

        Assert.Null(app.Achievements);
        Assert.Equal(TimeSpan.FromMinutes(5), app.Playtime);
    }

    [Fact]
    public void GetKnownApps_ShouldReadStoreMetadataFromTheModernAppInfoFormat()
    {
        _profile.Add(new SteamProfileApp(620, "Portal 2")
        {
            Genres = new[] { 1, 25 }, StoreTags = new[] { 1664, 4182, 1685 }, Categories = new[] { 2, 9, 38 },
            Languages = new[] { "english", "brazilian" }, ReviewPercentage = 98, ReviewScore = 9, MetacriticScore = 95,
            ReleaseDate = new DateTimeOffset(2011, 4, 18, 0, 0, 0, TimeSpan.Zero), ControllerSupport = "full", Developer = "Valve", DeckCategory = 3
        }).Write();

        var app = CreateFallback().GetKnownApps()[620];

        Assert.Equal(new GameMetadata
        {
            GenreIds = new[] { 1, 25 }, StoreTagIds = new[] { 1664, 4182, 1685 }, Languages = new[] { "english", "brazilian" },
            ReviewPercentage = 98, ReviewScore = 9, MetacriticScore = 95, Developer = "Valve", ControllerSupport = ControllerSupport.Full,
            ReleaseDate = new DateTimeOffset(2011, 4, 18, 0, 0, 0, TimeSpan.Zero)
        }, app.Metadata);
        Assert.Equal(new[] { 2, 9, 38 }, app.StoreCategoryIds);
        Assert.Equal(SteamDeckCompatibility.Verified, app.DeckCompatibility);
        Assert.Equal("Game", app.Type);
    }

    [Fact]
    public void GetKnownApps_ShouldNotReportMissingReviewsAsZeroPercent()
    {
        _profile.Add(
            new SteamProfileApp(10, "No reviews") { ReviewPercentage = 0, ReviewScore = 0, MetacriticScore = 0 },
            new SteamProfileApp(20, "Hated") { ReviewPercentage = 0, ReviewScore = 1 },
            new SteamProfileApp(30, "Bare")).Write();

        var apps = CreateFallback().GetKnownApps();

        Assert.Equal(GameMetadata.Empty, apps[10].Metadata);
        Assert.Equal(0, apps[20].Metadata.ReviewPercentage);
        Assert.Equal(GameMetadata.Empty, apps[30].Metadata);
    }

    [Fact]
    public void DescribeApps_ShouldAnswerAboutAppsOutsideTheProfile()
    {
        _profile.Add(
            new SteamProfileApp(10, "Mine") { PlaytimeMinutes = 5 },
            new SteamProfileApp(20, "Family game") { InProfile = false, Genres = new[] { 3 }, ReviewPercentage = 91 }).Write();
        var fallback = CreateFallback();

        Assert.DoesNotContain(20u, fallback.GetKnownApps().Keys);
        var described = ((ISteamVdfFallback)fallback).DescribeApps(new[] { 20u, 999u });

        var app = Assert.Single(described).Value;
        Assert.Equal("Family game", app.Name);
        Assert.Equal(91, app.Metadata.ReviewPercentage);
        Assert.Null(app.Playtime);
        Assert.Equal(OwnershipType.Unknown, app.OwnershipType);
        Assert.Equal("Mine", fallback.GetKnownApps()[10].Name);
    }

    [Theory]
    [InlineData(null, new[] { "common", "extended", "config" })]
    [InlineData("common", new[] { "common" })]
    public void ParseAppInfo_ShouldReadOnlyTheRequestedScope(string? section, string[] expectedSections)
    {
        using var stream = new MemoryStream();
        ValveDocumentWriter.WriteAppInfo(stream, new[] { 10u, 20u, 30u }.Select(id =>
            new KeyValuePair<uint, ValveObject>(id, SteamProfileBuilder.BuildAppInfo(new SteamProfileApp(id, "Game " + id) { Developer = "Studio" }))));
        stream.Position = 0;

        var entries = new ValveBinaryVdfParser().ParseAppInfo(stream, new AppInfoScope(new HashSet<uint> { 10, 30, 99 }, section));

        Assert.Equal(new[] { 10u, 30u }, entries.Keys.OrderBy(id => id));
        Assert.Equal("Game 30", entries[30].FindPath("common", "name")!.Value);
        Assert.Equal(expectedSections, entries[30].Children.Where(child => child.Value.IsObject).Select(child => child.Key));
    }

    public void Dispose()
    {
        if (Directory.Exists(_steamRoot)) Directory.Delete(_steamRoot, recursive: true);
    }

    private SteamVdfFallback CreateFallback()
        => new(_steamRoot, new DefaultFileAccessor(), new ValveTextVdfParser(), new ValveBinaryVdfParser(), new FixedTime(Now));

    private sealed class FixedTime(DateTimeOffset now) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => now;
    }
}
