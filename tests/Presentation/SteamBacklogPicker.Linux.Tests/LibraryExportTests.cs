using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Domain;
using Domain.Selection;
using FluentAssertions;
using Microsoft.Extensions.DependencyInjection;
using SteamBacklogPicker.Linux.Composition;
using SteamBacklogPicker.Linux.Services.Export;
using SteamBacklogPicker.Linux.Views;
using SteamBacklogPicker.UI.Services.Export;
using SteamBacklogPicker.UI.Services.GameArt;
using SteamBacklogPicker.UI.Services.Launch;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Notifications;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests;

public sealed class LibraryExportTests : IDisposable
{
    private readonly string _temporaryDirectory = Path.Combine(Path.GetTempPath(), "sbp-export-" + Guid.NewGuid().ToString("N"));

    public LibraryExportTests() => Directory.CreateDirectory(_temporaryDirectory);

    public void Dispose() => Directory.Delete(_temporaryDirectory, recursive: true);

    [Fact]
    public async Task WriteAsync_ShouldMatchTheSharedContract()
    {
        var shared = SharedExport.Load();

        var csv = await WriteAsync(LibraryExportFormat.Csv);
        var json = await WriteAsync(LibraryExportFormat.Json);

        csv.Take(3).Should().NotEqual(new byte[] { 0xEF, 0xBB, 0xBF }, "machine consumers should not see a BOM in the first header");
        Encoding.UTF8.GetString(csv).Should().Be(string.Concat(shared.Csv.Select(line => line + "\r\n")));
        Normalize(JsonNode.Parse(json)!).Should().Be(Normalize(shared.Json));

        async Task<byte[]> WriteAsync(LibraryExportFormat format)
        {
            using var stream = new MemoryStream();
            var statuses = shared.Games.ToDictionary(game => game.AppId, game => Enum.Parse<BacklogStatus>(game.Status));
            await LibraryExporter.WriteAsync(stream, format, shared.Games.Select(game => game.ToEntry()).ToArray(),
                game => statuses[game.SteamAppId!.Value], shared.Account, shared.ExportedAt.ToOffset(TimeSpan.FromHours(-3)));
            return stream.ToArray();
        }

        // Property order included. Escapes such as \u00E7 and the character itself are the same text.
        static string Normalize(JsonNode node) => node.ToJsonString(new JsonSerializerOptions { WriteIndented = true });
    }

#pragma warning disable CS0618 // Legacy state must still export as a current install state.
    [Fact]
    public async Task WriteAsync_ShouldNormalizeTheLegacySharedState()
    {
        using var stream = new MemoryStream();
        var game = new GameEntry { Id = GameIdentifier.ForSteam(30), Title = "Legacy share", InstallState = InstallState.Shared };

        await LibraryExporter.WriteAsync(stream, LibraryExportFormat.Csv, new[] { game }, _ => BacklogStatus.None, "local", DateTimeOffset.UnixEpoch);

        Encoding.UTF8.GetString(stream.ToArray()).Should().Contain("30,Steam,30,Legacy share,Unknown,Available,Game,None,");
    }
#pragma warning restore CS0618

    [Fact]
    public void SuggestFileName_ShouldUseTimestampAndExtension()
    {
        var now = new DateTimeOffset(2026, 12, 15, 9, 8, 7, TimeSpan.Zero);

        LibraryExporter.SuggestFileName(LibraryExportFormat.Csv, now).Should().Be("steam-library-20261215-090807.csv");
        LibraryExporter.SuggestFileName(LibraryExportFormat.Json, now).Should().Be("steam-library-20261215-090807.json");
    }

    [Fact]
    public async Task DocumentsDestination_ShouldCreateFileInConfiguredDirectory()
    {
        var directory = Path.Combine(_temporaryDirectory, "exports");
        var destination = new DocumentsLibraryExportDestination(directory);

        var target = await destination.OpenAsync("library.csv", LibraryExportFormat.Csv, CancellationToken.None);
        await using (target!.Stream)
        {
            await target.Stream.WriteAsync(Encoding.UTF8.GetBytes("ok"));
        }

        target.DisplayName.Should().Be(Path.Combine(directory, "library.csv"));
        (await File.ReadAllTextAsync(target.DisplayName)).Should().Be("ok");
    }

    [Fact]
    public async Task ExportLibraryAsync_ShouldExportWholeLibraryIgnoringFilters()
    {
        var backlog = new BacklogStore(Path.Combine(_temporaryDirectory, "backlog.json"));
        backlog.SetStatus("local", 30, BacklogStatus.Hidden);
        var destination = new MemoryDestination();
        using var viewModel = CreateViewModel(destination, backlog);
        await viewModel.InitializeAsync();
        viewModel.OwnershipFilter = "family";
        viewModel.SearchText = "Family";
        viewModel.EligibleGameCount.Should().Be(1);

        await viewModel.ExportLibraryAsync(LibraryExportFormat.Json);

        destination.RequestedFileName.Should().EndWith(".json");
        using var document = JsonDocument.Parse(destination.Written);
        var games = document.RootElement.GetProperty("games").EnumerateArray().ToArray();
        games.Select(game => game.GetProperty("steamAppId").GetUInt32()).Should().BeEquivalentTo(new uint[] { 10, 20, 30 });
        games.Single(game => game.GetProperty("steamAppId").GetUInt32() == 30)
            .GetProperty("backlogStatus").GetString().Should().Be("Hidden");
        viewModel.StatusMessage.Should().Be("Exported 3 games to memory://library.json");
        viewModel.IsExporting.Should().BeFalse();
    }

    [Fact]
    public async Task ExportLibraryAsync_ShouldReportCancellationAndFailure()
    {
        var destination = new MemoryDestination { Cancel = true };
        using var viewModel = CreateViewModel(destination, new BacklogStore(Path.Combine(_temporaryDirectory, "backlog.json")));
        await viewModel.InitializeAsync();

        await viewModel.ExportLibraryAsync(LibraryExportFormat.Csv);
        viewModel.StatusMessage.Should().Be("Export canceled.");

        destination.Cancel = false;
        destination.Failure = new IOException("disk full");
        await viewModel.ExportLibraryAsync(LibraryExportFormat.Csv);
        viewModel.StatusMessage.Should().Be("Could not export the library: disk full");
        viewModel.ExportCsvCommand.CanExecute(null).Should().BeTrue();
    }

    [Fact]
    public async Task ExportCommands_ShouldBeDisabledWithoutLibrary()
    {
        using var viewModel = CreateViewModel(new MemoryDestination(), new BacklogStore(Path.Combine(_temporaryDirectory, "backlog.json")), Array.Empty<GameEntry>());
        await viewModel.InitializeAsync();

        viewModel.ExportCsvCommand.CanExecute(null).Should().BeFalse();
        viewModel.ExportJsonCommand.CanExecute(null).Should().BeFalse();
    }

    [AvaloniaFact]
    public async Task SettingsPage_ShouldExportCsvFromButton()
    {
        var destination = new MemoryDestination();
        using var viewModel = CreateViewModel(destination, new BacklogStore(Path.Combine(_temporaryDirectory, "backlog.json")));
        await viewModel.InitializeAsync();
        var window = new MainWindow(viewModel) { Width = 980, Height = 680 };
        window.Show();
        try
        {
            window.FindControl<Button>("SettingsNavigation")!.Command!.Execute("settings");
            Dispatcher.UIThread.RunJobs();
            window.FindControl<Border>("ExportCard")!.IsEffectivelyVisible.Should().BeTrue();

            var button = window.FindControl<Button>("ExportCsvButton")!;
            button.Command!.CanExecute(null).Should().BeTrue();
            button.Command.Execute(null);
            var deadline = DateTime.UtcNow.AddSeconds(5);
            while (destination.Written.Length == 0 && DateTime.UtcNow < deadline)
            {
                Dispatcher.UIThread.RunJobs();
                await Task.Delay(10);
            }

            Encoding.UTF8.GetString(destination.Written).Should().StartWith("steam_app_id,");
        }
        finally
        {
            window.Close();
        }
    }

    [Fact]
    public void AddLinuxApplicationServices_ShouldUseSaveDialogDestination()
    {
        var services = new ServiceCollection();
        services.AddLinuxApplicationServices();
        using var provider = services.BuildServiceProvider();

        provider.GetRequiredService<ILibraryExportDestination>().Should().BeOfType<AvaloniaLibraryExportDestination>();
    }

    private MainViewModel CreateViewModel(ILibraryExportDestination destination, BacklogStore backlog, IReadOnlyList<GameEntry>? games = null)
    {
        var localization = new LocalizationService();
        localization.SetLanguage("en-US");
        return new MainViewModel(
            new SelectionEngine(Path.Combine(_temporaryDirectory, "settings.json")),
            new FakeLibraryService(games ?? SampleGames()),
            new NullArtLocator(),
            new NullToastNotificationService(),
            localization,
            new NullLaunchService(),
            backlogStore: backlog,
            exportDestination: destination);
    }

    private static GameEntry[] SampleGames() => new[]
    {
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(10),
            Title = "Owned game",
            OwnershipType = OwnershipType.Owned,
            InstallState = InstallState.Installed,
        },
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(20),
            Title = "Family, \"Shared\" Edition",
            OwnershipType = OwnershipType.FamilyShared,
            InstallState = InstallState.Available,
        },
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(30),
            Title = "Soundtrack",
            InstallState = InstallState.Available,
            ProductCategory = ProductCategory.Soundtrack,
        },
    };

    /// <summary>The contract that the macOS app also has to satisfy.</summary>
    private sealed record SharedExport(string Account, DateTimeOffset ExportedAt, SharedGame[] Games, string[] Csv, JsonNode Json)
    {
        public static SharedExport Load()
        {
            var path = Path.Combine(AppContext.BaseDirectory, "SharedCases", "library-export.json");
            return JsonSerializer.Deserialize<SharedExport>(File.ReadAllText(path), new JsonSerializerOptions(JsonSerializerDefaults.Web))!;
        }
    }

    private sealed record SharedGame(uint AppId, string Title, string Ownership, string InstallState, string Category, string Status)
    {
        public long? Size { get; init; }
        public DateTimeOffset? LastPlayed { get; init; }
        public string[] Collections { get; init; } = Array.Empty<string>();
        public int[] StoreCategories { get; init; } = Array.Empty<int>();
        public string Deck { get; init; } = "Unknown";
        public string[] Platforms { get; init; } = Array.Empty<string>();
        public int? Minutes { get; init; }
        public int? RecentMinutes { get; init; }
        public int? Unlocked { get; init; }
        public int? Total { get; init; }
        public int[] Genres { get; init; } = Array.Empty<int>();
        public int[] Tags { get; init; } = Array.Empty<int>();
        public int? Reviews { get; init; }
        public int? Metacritic { get; init; }
        public string? Released { get; init; }
        public string? Developer { get; init; }
        public string Controller { get; init; } = "Unknown";
        public string[] Languages { get; init; } = Array.Empty<string>();

        public GameEntry ToEntry() => new()
        {
            Id = GameIdentifier.ForSteam(AppId),
            Title = Title,
            OwnershipType = Enum.Parse<OwnershipType>(Ownership),
            InstallState = Enum.Parse<InstallState>(InstallState),
            ProductCategory = Enum.Parse<ProductCategory>(Category),
            SizeOnDisk = Size,
            LastPlayed = LastPlayed,
            Tags = Collections,
            StoreCategoryIds = StoreCategories,
            DeckCompatibility = Enum.Parse<SteamDeckCompatibility>(Deck),
            SupportedPlatforms = Platforms.Select(Enum.Parse<SteamPlatform>).ToArray(),
            // Whole minutes are exported, so the seconds of a session must not round them up.
            Playtime = Minutes is { } minutes ? TimeSpan.FromMinutes(minutes) + TimeSpan.FromSeconds(59) : null,
            RecentPlaytime = RecentMinutes is { } recent ? TimeSpan.FromMinutes(recent) : null,
            Achievements = Unlocked is { } unlocked ? new AchievementProgress(unlocked, Total!.Value) : null,
            Metadata = new GameMetadata
            {
                GenreIds = Genres,
                StoreTagIds = Tags,
                ReviewPercentage = Reviews,
                MetacriticScore = Metacritic,
                ReleaseDate = Released is null ? null : DateTimeOffset.Parse(Released + "T00:00:00Z", CultureInfo.InvariantCulture),
                Developer = Developer,
                ControllerSupport = Enum.Parse<ControllerSupport>(Controller),
                Languages = Languages,
            },
        };
    }

    private sealed class MemoryDestination : ILibraryExportDestination
    {
        private MemoryStream? _stream;

        public bool Cancel { get; set; }

        public Exception? Failure { get; set; }

        public string? RequestedFileName { get; private set; }

        public byte[] Written => _stream?.ToArray() ?? Array.Empty<byte>();

        public Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken)
        {
            RequestedFileName = suggestedFileName;
            if (Failure is not null) throw Failure;
            if (Cancel) return Task.FromResult<LibraryExportTarget?>(null);
            _stream = new MemoryStream();
            return Task.FromResult<LibraryExportTarget?>(new LibraryExportTarget(_stream, "memory://library." + format.FileExtension()));
        }
    }

    private sealed class FakeLibraryService : IGameLibraryService
    {
        private readonly IReadOnlyList<GameEntry> _games;

        public FakeLibraryService(IReadOnlyList<GameEntry> games) => _games = games;

        public Task<IReadOnlyList<GameEntry>> GetLibraryAsync(CancellationToken cancellationToken = default) => Task.FromResult(_games);
    }

    private sealed class NullArtLocator : IGameArtLocator
    {
        public string? FindHeroImage(GameEntry game) => null;
    }

    private sealed class NullLaunchService : IGameLaunchService
    {
        public GameLaunchOptions GetLaunchOptions(GameEntry game) => GameLaunchOptions.Empty;
    }
}
