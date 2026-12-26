using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Export;
using SteamBacklogPicker.UI.Services.GameArt;
using SteamBacklogPicker.UI.Services.Launch;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Notifications;
using SteamBacklogPicker.UI.Services.Preferences;
using SteamBacklogPicker.UI.ViewModels;

namespace WorkspaceTestUtilities;

/// <summary>The shared workspace with real services, a fixed clock and no screen.</summary>
public sealed class WorkspaceFixture : IDisposable
{
    public const int Strategy = 2;
    public const int Rpg = 3;
    public const int Adventure = 25;

    public static readonly DateTimeOffset Now = new(2026, 12, 20, 15, 0, 0, TimeSpan.Zero);

    private readonly string _directory = Path.Combine(Path.GetTempPath(), "sbp-workspace-" + Guid.NewGuid().ToString("N"));

    public WorkspaceFixture(params GameEntry[] games) : this(games, "en-US", null)
    {
    }

    public WorkspaceFixture(IReadOnlyList<GameEntry> games, string language, UserPreferencesStore? preferences,
        Func<FakeLibrary, IGameLibraryService>? synchronize = null, ILibraryExportDestination? exportDestination = null)
    {
        Directory.CreateDirectory(_directory);
        Library = new FakeLibrary { Games = games };
        Engine = new SelectionEngine(Path.Combine(_directory, "settings.json"), () => Now);
        Preferences = preferences ?? new UserPreferencesStore();
        Localization.SetLanguage(language);
        ViewModel = new MainViewModel(Engine, synchronize?.Invoke(Library) ?? Library, new NoArtwork(), Toasts, Localization, new GameLaunchService(Localization),
            info => { StartedUris.Add(info.FileName); return null; }, Backlog, exportDestination: exportDestination, userPreferences: Preferences, timeProvider: Clock);
    }

    public FakeLibrary Library { get; }

    public SelectionEngine Engine { get; }

    public BacklogStore Backlog { get; } = new();

    public UserPreferencesStore Preferences { get; }

    public LocalizationService Localization { get; } = new();

    public FixedClock Clock { get; } = new(Now);

    public RecordedToasts Toasts { get; } = new();

    public List<string> StartedUris { get; } = new();

    public MainViewModel ViewModel { get; }

    public static async Task<WorkspaceFixture> OpenAsync(params GameEntry[] games)
    {
        var fixture = new WorkspaceFixture(games);
        await fixture.ViewModel.InitializeAsync();
        return fixture;
    }

    public static GameEntry Game(
        uint id,
        string title,
        int? minutes = null,
        int? idleDays = null,
        int? reviews = null,
        int[]? genres = null,
        int[]? tags = null,
        string? developer = null,
        long? size = null,
        InstallState state = InstallState.Available,
        ProductCategory category = ProductCategory.Game) => new()
    {
        Id = GameIdentifier.ForSteam(id),
        Title = title,
        OwnershipType = OwnershipType.Owned,
        InstallState = state,
        ProductCategory = category,
        SizeOnDisk = size,
        Playtime = minutes is { } played ? TimeSpan.FromMinutes(played) : null,
        LastPlayed = idleDays is { } days ? Now.AddDays(-days) : null,
        Metadata = new GameMetadata
        {
            GenreIds = genres ?? Array.Empty<int>(),
            StoreTagIds = tags ?? Array.Empty<int>(),
            ReviewPercentage = reviews,
            Developer = developer,
        },
    };

    /// <summary>Eight games that together cover every state the pages can show.</summary>
    public static GameEntry[] SampleLibrary() => new[]
    {
        Game(10, "Alder", minutes: 0, reviews: 96, genres: new[] { Adventure }, developer: "Two Moths", size: 5_000_000_000, state: InstallState.Installed),
        Game(20, "Birch", minutes: 900, idleDays: 3, reviews: 84, genres: new[] { Rpg }, developer: "Undertow"),
        Game(30, "Cedar", minutes: 30, idleDays: 200, reviews: 71, genres: new[] { Strategy, Adventure }),
        Game(40, "Dogwood", minutes: 0, reviews: 91, genres: new[] { Strategy }),
        Game(50, "Elm", minutes: 6_100, idleDays: 700, genres: new[] { Rpg }),
        Game(60, "Fir", minutes: 0, genres: new[] { Adventure }),
        Game(70, "Ginkgo", minutes: 45, idleDays: 1, reviews: 60),
        Game(80, "Hazel", minutes: 0, reviews: 88, genres: new[] { Adventure }),
    };

    public LibraryCardViewModel Card(uint id) => ViewModel.VisibleGames.Single(card => card.AppId == id);

    public string[] Titles() => ViewModel.VisibleGames.Select(card => card.Title).ToArray();

    public DrawModeViewModel Mode(DrawMode mode) => ViewModel.DrawModes.Single(option => option.Mode == mode);

    public async Task DrawAsync()
    {
        // The command of an earlier draw ends a moment after the draw itself.
        await WaitUntilAsync(() => ViewModel.DrawCommand.CanExecute(null));
        ViewModel.DrawCommand.Execute(null);
        await WaitUntilAsync(() => !ViewModel.IsDrawing);
    }

    /// <summary>Replaces the library and waits for the whole update, not just for the first notification.</summary>
    public async Task RefreshAsync(params GameEntry[] games)
    {
        Library.Games = games;
        ViewModel.RefreshCommand.Execute(null);
        await WaitUntilAsync(() => ViewModel.RefreshCommand.CanExecute(null));
    }

    public async Task ChangeLanguageAsync(string language)
    {
        // A new language also reloads the library, because Steam names games per language.
        ViewModel.ChangeLanguageCommand.Execute(language);
        await WaitUntilAsync(() => ViewModel.RefreshCommand.CanExecute(null) && !ViewModel.IsRefreshing);
    }

    public static async Task WaitUntilAsync(Func<bool> completed)
    {
        var timeout = Stopwatch.StartNew();
        while (!completed() && timeout.Elapsed < TimeSpan.FromSeconds(10)) await Task.Delay(5);
        completed().Should().BeTrue("the operation should finish within the test deadline");
    }

    /// <summary>Puts a directory where the engine keeps its file, so every later save fails.</summary>
    public void BlockSettingsFile()
    {
        var path = Path.Combine(_directory, "settings.json");
        File.Delete(path);
        Directory.CreateDirectory(Path.Combine(path, "occupied"));
    }

    public void Dispose()
    {
        ViewModel.Dispose();
        Directory.Delete(_directory, recursive: true);
    }

    public sealed class FakeLibrary : IGameLibraryService
    {
        public IReadOnlyList<GameEntry> Games { get; set; } = Array.Empty<GameEntry>();

        /// <summary>Keeps every read waiting until it completes.</summary>
        public Task Ready { get; set; } = Task.CompletedTask;

        public async Task<IReadOnlyList<GameEntry>> GetLibraryAsync(CancellationToken cancellationToken = default)
        {
            await Ready.WaitAsync(cancellationToken).ConfigureAwait(false);
            return Games;
        }
    }

    public sealed class FixedClock(DateTimeOffset now) : TimeProvider
    {
        public DateTimeOffset Current { get; set; } = now;

        public override TimeZoneInfo LocalTimeZone => TimeZoneInfo.Utc;

        public override DateTimeOffset GetUtcNow() => Current;
    }

    public sealed class RecordedToasts : IToastNotificationService
    {
        public List<string> Titles { get; } = new();

        public void ShowGameSelected(GameEntry game, string? coverImagePath) => Titles.Add(game.Title);
    }

    private sealed class NoArtwork : IGameArtLocator
    {
        public string? FindHeroImage(GameEntry game) => null;
    }
}
