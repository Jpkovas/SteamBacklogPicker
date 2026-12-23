using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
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
    public async Task WriteAsync_ShouldWriteEscapedCsvWithEveryGame()
    {
        using var stream = new MemoryStream();

        await LibraryExporter.WriteAsync(stream, LibraryExportFormat.Csv, SampleGames(),
            game => game.SteamAppId == 20 ? BacklogStatus.Playing : BacklogStatus.None,
            "local", DateTimeOffset.UnixEpoch);

        var bytes = stream.ToArray();
        bytes.Take(3).Should().NotEqual(new byte[] { 0xEF, 0xBB, 0xBF }, "machine consumers should not see a BOM in the first header");
        var lines = Encoding.UTF8.GetString(bytes).Split("\r\n", StringSplitOptions.RemoveEmptyEntries);
        lines.Should().HaveCount(4);
        lines[0].Should().Be(string.Join(',', LibraryExporter.CsvColumns));
        lines[1].Should().Be("10,Steam,10,Owned game,Owned,Installed,Game,None,2048,2024-05-01T12:30:00Z,Verified,Windows|Linux,RPG|Favorites,2|22"
            + ",754,30,12,40,RPG|999999,Souls-like,96,94,2022-02-25,\"FromSoftware, Inc.\",Full,english|brazilian");
        lines[2].Should().Be("20,Steam,20,\"Family, \"\"Shared\"\" Edition\",FamilyShared,Available,Game,Playing,,,Unknown,,,"
            + ",,,,,,,,,,,Unknown,", "missing data stays empty instead of turning into zeros");
        lines[3].Should().StartWith("30,Steam,30,Legacy share,Unknown,Available,Soundtrack,None");
    }

    [Fact]
    public async Task WriteAsync_ShouldWriteParseableJsonWithCounts()
    {
        using var stream = new MemoryStream();
        var exportedAt = new DateTimeOffset(2026, 12, 15, 10, 0, 0, TimeSpan.FromHours(-3));

        await LibraryExporter.WriteAsync(stream, LibraryExportFormat.Json, SampleGames(),
            _ => BacklogStatus.WantToPlay, "76561198000000000", exportedAt);

        using var document = JsonDocument.Parse(stream.ToArray());
        var root = document.RootElement;
        root.GetProperty("schemaVersion").GetInt32().Should().Be(LibraryExporter.SchemaVersion);
        root.GetProperty("exportedAt").GetDateTimeOffset().Should().Be(exportedAt);
        root.GetProperty("account").GetString().Should().Be("76561198000000000");
        root.GetProperty("gameCount").GetInt32().Should().Be(3);
        root.GetProperty("ownedCount").GetInt32().Should().Be(1);
        root.GetProperty("familySharedCount").GetInt32().Should().Be(1);
        root.GetProperty("installedCount").GetInt32().Should().Be(1);
        var games = root.GetProperty("games").EnumerateArray().ToArray();
        games.Should().HaveCount(3);
        games[0].GetProperty("steamAppId").GetUInt32().Should().Be(10);
        games[0].GetProperty("platforms").EnumerateArray().Select(value => value.GetString()).Should().Equal("Windows", "Linux");
        games[0].GetProperty("storeCategoryIds").EnumerateArray().Select(value => value.GetInt32()).Should().Equal(2, 22);
        games[0].GetProperty("playtimeMinutes").GetInt32().Should().Be(754);
        games[0].GetProperty("genres").EnumerateArray().Select(value => value.GetString()).Should().Equal("RPG", "999999");
        games[0].GetProperty("releaseDate").GetString().Should().Be("2022-02-25");
        games[1].GetProperty("playtimeMinutes").ValueKind.Should().Be(JsonValueKind.Null);
        games[1].GetProperty("releaseDate").ValueKind.Should().Be(JsonValueKind.Null);
        games[1].GetProperty("tags").GetArrayLength().Should().Be(0);
        games[1].GetProperty("title").GetString().Should().Be("Family, \"Shared\" Edition");
        games[1].GetProperty("ownership").GetString().Should().Be("FamilyShared");
        games[1].GetProperty("sizeOnDiskBytes").ValueKind.Should().Be(JsonValueKind.Null);
        games[1].GetProperty("backlogStatus").GetString().Should().Be("WantToPlay");
        games[2].GetProperty("installState").GetString().Should().Be("Available");
    }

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
            SizeOnDisk = 2048,
            LastPlayed = new DateTimeOffset(2024, 5, 1, 9, 30, 0, TimeSpan.FromHours(-3)),
            Tags = new[] { "RPG", " ", "Favorites" },
            StoreCategoryIds = new[] { 2, 22 },
            DeckCompatibility = SteamDeckCompatibility.Verified,
            SupportedPlatforms = new[] { SteamPlatform.Windows, SteamPlatform.Linux },
            Playtime = TimeSpan.FromMinutes(754),
            RecentPlaytime = TimeSpan.FromMinutes(30),
            Achievements = new AchievementProgress(12, 40),
            Metadata = new GameMetadata
            {
                // The second genre does not exist in the vocabulary.
                GenreIds = new[] { 3, 999999 },
                StoreTagIds = new[] { 29482 },
                ReviewPercentage = 96,
                MetacriticScore = 94,
                ReleaseDate = new DateTimeOffset(2022, 2, 25, 0, 0, 0, TimeSpan.Zero),
                Developer = "FromSoftware, Inc.",
                ControllerSupport = ControllerSupport.Full,
                Languages = new[] { "english", "brazilian" },
            },
        },
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(20),
            Title = "Family, \"Shared\" Edition",
            OwnershipType = OwnershipType.FamilyShared,
            InstallState = InstallState.Available,
        },
#pragma warning disable CS0618 // Legacy state must still export as a current install state.
        new GameEntry
        {
            Id = GameIdentifier.ForSteam(30),
            Title = "Legacy share",
            InstallState = InstallState.Shared,
            ProductCategory = ProductCategory.Soundtrack,
        },
#pragma warning restore CS0618
    };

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
