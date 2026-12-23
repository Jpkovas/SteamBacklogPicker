using System;
using System.IO;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Preferences;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class UserPreferencesStoreTests : IDisposable
{
    private readonly string _directory = Path.Combine(Path.GetTempPath(), "sbp-preferences-" + Guid.NewGuid().ToString("N"));

    public UserPreferencesStoreTests() => Directory.CreateDirectory(_directory);

    private string FilePath => Path.Combine(_directory, "nested", "preferences.json");

    public void Dispose() => Directory.Delete(_directory, recursive: true);

    [Fact]
    public void Update_ShouldSurviveARestart()
    {
        new UserPreferencesStore(FilePath).Update(preferences => preferences with
        {
            Language = "pt-BR", LibrarySort = LibrarySort.BestReviewed, RevealAnimation = false
        }).Should().BeTrue();

        new UserPreferencesStore(FilePath).Current.Should().Be(new UserPreferences
        {
            Language = "pt-BR", LibrarySort = LibrarySort.BestReviewed, RevealAnimation = false
        });
        Directory.GetFiles(Path.GetDirectoryName(FilePath)!).Should().ContainSingle("temporary files must not pile up");
    }

    [Theory]
    [InlineData("")]
    [InlineData("not json")]
    [InlineData("[]")]
    [InlineData("null")]
    public void Constructor_ShouldFallBackToDefaultsWhenTheFileIsDamaged(string content)
    {
        Write(content);

        new UserPreferencesStore(FilePath).Current.Should().Be(new UserPreferences());
    }

    [Fact]
    public void Constructor_ShouldKeepTheValidFieldsOfAPartlyDamagedFile()
    {
        Write("""{"Language":12,"LibrarySort":"Alphabetical","RevealAnimation":false,"Unknown":{}}""");

        new UserPreferencesStore(FilePath).Current.Should().Be(new UserPreferences { RevealAnimation = false });
    }

    [Fact]
    public void Update_ShouldApplyTheChangeAndReportWhenItCannotBeSaved()
    {
        // A directory in the place of the file makes every save fail.
        Directory.CreateDirectory(FilePath);
        var store = new UserPreferencesStore(FilePath);

        store.Update(preferences => preferences with { RevealAnimation = false }).Should().BeFalse();

        store.Current.RevealAnimation.Should().BeFalse();
    }

    private void Write(string content)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(FilePath)!);
        File.WriteAllText(FilePath, content);
    }
}
