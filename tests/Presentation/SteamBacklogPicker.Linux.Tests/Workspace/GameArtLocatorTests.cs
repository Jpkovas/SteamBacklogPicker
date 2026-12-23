using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.GameArt;
using SteamDiscovery;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class GameArtLocatorTests : IDisposable
{
    private const string Version = "cf8cec802dc47d0f24b75f9eee135e96812e2652";
    private const string OlderVersion = "0daf3933d392d7bb7c5a890917e20c917fcc458e";
    private readonly string _steam = Path.Combine(Path.GetTempPath(), "SteamBacklogPicker.Tests", Guid.NewGuid().ToString("N"));

    [Theory]
    [InlineData("10_library_hero.jpg")]
    [InlineData("10/library_hero.jpg")]
    [InlineData("10/" + Version + "/library_hero.jpg")]
    public void FindHeroImage_ShouldFindThePictureInEveryLayoutThatSteamUsed(string name)
    {
        var picture = AddPicture(name);

        Find().Should().Be(picture);
    }

    [Fact]
    public void FindHeroImage_ShouldUseTheVersionThatSteamDownloadedLast()
    {
        AddPicture("10/library_hero.jpg", new DateTime(2024, 1, 1));
        var current = AddPicture($"10/{OlderVersion}/library_hero.jpg", new DateTime(2026, 1, 1));
        AddPicture($"10/{Version}/library_hero.jpg", new DateTime(2025, 1, 1));

        Find().Should().Be(current);
    }

    [Theory]
    [InlineData("library_header.jpg")]
    [InlineData("header.jpg")]
    [InlineData("library_capsule.jpg")]
    public void FindHeroImage_ShouldFallBackToAnotherPictureOfTheGame(string name)
    {
        AddPicture($"10/{Version}/logo.png");
        AddPicture($"10/{Version}/library_hero_blur.jpg");
        var picture = AddPicture($"10/{OlderVersion}/{name}");

        Find().Should().Be(picture);
    }

    [Fact]
    public void FindHeroImage_ShouldPreferTheWidePictureOverOneInAnOlderLayout()
    {
        AddPicture("10_library_600x900.jpg");
        var wide = AddPicture($"10/{Version}/library_hero.jpg");

        Find().Should().Be(wide);
    }

    [Fact]
    public void FindHeroImage_ShouldUseTheAddressOnTheWebWithoutALocalPicture()
    {
        AddPicture("100_library_hero.jpg");
        AddPicture($"100/{Version}/library_hero.jpg");

        Find().Should().Be("https://cdn.cloudflare.steamstatic.com/steam/apps/10/library_hero.jpg");
    }

    private string? Find() => new SteamGameArtLocator(new LocatorStub(_steam)).FindHeroImage(new GameEntry { Id = GameIdentifier.ForSteam(10) });

    private string AddPicture(string name, DateTime? downloaded = null)
    {
        var path = Path.Combine([_steam, "appcache", "librarycache", .. name.Split('/')]);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllBytes(path, [1]);
        if (downloaded is { } time) File.SetLastWriteTimeUtc(path, time);
        return path;
    }

    public void Dispose()
    {
        if (Directory.Exists(_steam)) Directory.Delete(_steam, recursive: true);
    }

    private sealed class LocatorStub(string root) : ISteamLibraryLocator
    {
        public IReadOnlyList<string> GetLibraryFolders() => [root];
        public void Refresh() { }
    }
}
