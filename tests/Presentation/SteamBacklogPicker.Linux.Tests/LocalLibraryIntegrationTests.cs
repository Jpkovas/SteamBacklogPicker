using Avalonia.Headless.XUnit;
using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamCatalog;
using SteamClientAdapter;
using SteamDiscovery;
using SteamTestUtilities.ValveFormat;
using ValveFormatParser;
using WorkspaceTestUtilities;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests;

/// <summary>Reads a synthetic Steam directory through the same services used by the application.</summary>
public sealed class LocalLibraryIntegrationTests : IDisposable
{
    private const ulong SteamId = 76561198000000000;
    private static readonly DateTimeOffset LastSession = new(2024, 5, 1, 20, 0, 0, TimeSpan.Zero);
    private readonly string _root = Path.Combine(Path.GetTempPath(), "SteamBacklogPicker.LocalLibrary.Tests", Guid.NewGuid().ToString("N"));

    [Fact]
    public async Task GetLibraryAsync_ShouldCarryActivityAndStoreDataForInstalledAndAvailableGames()
    {
        WriteProfile(
            new SteamProfileApp(10, "Installed game") { Installed = true, SizeOnDisk = 5_000, PlaytimeMinutes = 90, LastPlayed = LastSession, Achievements = (3, 10), Genres = [1], ReviewPercentage = 91, ReviewScore = 8 },
            new SteamProfileApp(20, "Available game") { StoreTags = [1716], Developer = "Studio", Languages = ["brazilian"] });

        var games = (await CreateProvider().GetLibraryAsync()).ToDictionary(game => game.SteamAppId!.Value);

        games[10].InstallState.Should().Be(InstallState.Installed);
        games[10].Playtime.Should().Be(TimeSpan.FromMinutes(90));
        games[10].LastPlayed.Should().Be(LastSession);
        games[10].Achievements.Should().Be(new AchievementProgress(3, 10));
        games[10].Metadata.GenreIds.Should().Equal(1);
        games[10].Metadata.ReviewPercentage.Should().Be(91);
        games[20].InstallState.Should().Be(InstallState.Available);
        games[20].PlayState.Should().Be(PlayState.NeverPlayed);
        games[20].Metadata.StoreTagIds.Should().Equal(1716);
        games[20].Metadata.Developer.Should().Be("Studio");
        games[20].Metadata.Languages.Should().Equal("brazilian");
    }

    [Fact]
    public async Task GetLibraryAsync_ShouldDescribeInstalledAppsThatAreNotInTheLocalProfile()
    {
        WriteProfile(
            new SteamProfileApp(10, "Mine") { PlaytimeMinutes = 90, LastPlayed = LastSession },
            new SteamProfileApp(20, "Proton") { Type = "Tool", Installed = true, InProfile = false },
            new SteamProfileApp(30, "Installed by someone else") { Installed = true, InProfile = false, Genres = [23] });

        var games = (await CreateProvider().GetLibraryAsync()).ToDictionary(game => game.SteamAppId!.Value);

        games[20].ProductCategory.Should().Be(ProductCategory.Tool, "a compatibility layer must never win a draw");
        games[20].InstallState.Should().Be(InstallState.Installed);
        games[30].ProductCategory.Should().Be(ProductCategory.Game);
        games[30].Metadata.GenreIds.Should().Equal(23);
        games[30].PlayState.Should().Be(PlayState.Unknown, "the profile says nothing about it");
    }

    [Fact]
    public async Task GetLibraryAsync_ShouldDescribeFamilyGamesThatAreNotInTheLocalProfile()
    {
        WriteProfile(
            new SteamProfileApp(10, "Mine") { PlaytimeMinutes = 90, LastPlayed = LastSession },
            new SteamProfileApp(20, "Borrowed") { InProfile = false, Genres = [23], ReviewPercentage = 97, ReviewScore = 9 });
        var family = new FamilyStub { Apps = [new FamilyApp { AppId = 20, Name = "Emprestado", Access = FamilyAppAccess.Shared }, new FamilyApp { AppId = 30, Access = FamilyAppAccess.Shared }] };

        var games = await SynchronizeAsync(family);

        var borrowed = games.Single(game => game.SteamAppId == 20);
        borrowed.Title.Should().Be("Emprestado");
        borrowed.OwnershipType.Should().Be(OwnershipType.FamilyShared);
        borrowed.PlayState.Should().Be(PlayState.NeverPlayed);
        borrowed.Metadata.GenreIds.Should().Equal(23);
        borrowed.Metadata.ReviewPercentage.Should().Be(97);
        borrowed.ProductCategory.Should().Be(ProductCategory.Game);
        games.Single(game => game.SteamAppId == 30).PlayState.Should().Be(PlayState.NeverPlayed, "the profile records every game that the account opened");
        games.Single(game => game.SteamAppId == 10).Playtime.Should().Be(TimeSpan.FromMinutes(90));
    }

    [Fact]
    public async Task GetLibraryAsync_ShouldNotAttributeLocalActivityToAnotherConnectedAccount()
    {
        WriteProfile(
            new SteamProfileApp(10, "Mine") { Installed = true, PlaytimeMinutes = 90, RecentMinutes = 30, LastPlayed = LastSession, Achievements = (3, 10), Genres = [1] },
            new SteamProfileApp(20, "Borrowed") { InProfile = false, Genres = [23] });
        var family = new FamilyStub { CurrentIdentity = new SteamSessionIdentity(SteamId + 1, "other"), Apps = [new FamilyApp { AppId = 20, Access = FamilyAppAccess.Shared }] };

        var games = await SynchronizeAsync(family);

        var installed = games.Single(game => game.SteamAppId == 10);
        installed.PlayState.Should().Be(PlayState.Unknown);
        installed.RecentPlaytime.Should().BeNull();
        installed.Achievements.Should().BeNull();
        installed.Metadata.GenreIds.Should().Equal(new[] { 1 }, "store data is public and does not depend on the account");
        games.Single(game => game.SteamAppId == 20).PlayState.Should().Be(PlayState.Unknown);
    }

    [Fact]
    public async Task GetLibraryAsync_ShouldRestoreActivityAndStoreDataFromTheSavedSnapshot()
    {
        WriteProfile(new SteamProfileApp(10, "Mine")
        {
            PlaytimeMinutes = 90, LastPlayed = LastSession, Achievements = (3, 10), Genres = [1], StoreTags = [19, 9], Languages = ["english"],
            ReviewPercentage = 91, ReviewScore = 8, MetacriticScore = 80, ReleaseDate = LastSession.AddYears(-3), ControllerSupport = "partial", Developer = "Studio"
        });
        var saved = (await SynchronizeAsync(new FamilyStub())).Single();

        var restored = (await SynchronizeAsync(new FamilyStub(), new EmptyLibrary())).Single();

        restored.Should().Be(saved with { OwnershipType = OwnershipType.Unknown, InstallState = InstallState.Unknown, Tags = restored.Tags, StoreCategoryIds = restored.StoreCategoryIds, SupportedPlatforms = restored.SupportedPlatforms });
        restored.Playtime.Should().Be(TimeSpan.FromMinutes(90));
        restored.Metadata.ControllerSupport.Should().Be(ControllerSupport.Partial);
        File.ReadAllText(Path.Combine(SnapshotDirectory, SteamId + ".json")).Should().NotContain(nameof(GameEntry.PlayState));
    }

    [Fact]
    public async Task GetLibraryAsync_ShouldMergeActivityFromSeveralProviders()
    {
        var first = new ProviderStub(new GameEntry { Id = GameIdentifier.ForSteam(10), Title = "Game", Playtime = TimeSpan.FromHours(2), LastPlayed = LastSession, Achievements = new AchievementProgress(1, 2) });
        var second = new ProviderStub(new GameEntry { Id = GameIdentifier.ForSteam(10), Title = "Game", Playtime = TimeSpan.FromHours(1), LastPlayed = LastSession.AddDays(1), Metadata = new GameMetadata { Developer = "Studio" } });

        var game = (await new CombinedGameLibraryService([first, second]).GetLibraryAsync()).Single();

        game.Playtime.Should().Be(TimeSpan.FromHours(2));
        game.LastPlayed.Should().Be(LastSession.AddDays(1));
        game.Achievements.Should().Be(new AchievementProgress(1, 2));
        game.Metadata.Developer.Should().Be("Studio");
    }

    // On the interface thread, because that is where a change can arrive before the end of the interrupted read.
    [AvaloniaTheory]
    [InlineData("language")]
    [InlineData("network")]
    public async Task Workspace_ShouldLoadAgainWhenASettingInterruptsTheFirstRead(string setting)
    {
        WriteProfile();
        var read = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        CatalogLibraryService? service = null;
        using var workspace = new WorkspaceFixture([WorkspaceFixture.Game(10, "Mine")], "en-US", null,
            local => service = new CatalogLibraryService(local, CreateReader(), new CatalogStub(), new FamilyStub(), SnapshotDirectory));
        using var synchronization = service!;
        workspace.Library.Ready = read.Task;
        var loading = workspace.ViewModel.InitializeAsync();
        await WorkspaceFixture.WaitUntilAsync(() => synchronization.Status.IsBusy);

        // Both stop the synchronization in progress, because it was started with the previous value.
        if (setting == "language") workspace.ViewModel.ChangeLanguageCommand.Execute("pt-BR");
        else workspace.ViewModel.NetworkEnabled = false;
        read.SetResult();
        await loading;

        await WorkspaceFixture.WaitUntilAsync(() => !workspace.ViewModel.IsRefreshing && !synchronization.Status.IsBusy);
        workspace.Titles().Should().Equal("Mine");
    }

    public void Dispose()
    {
        if (Directory.Exists(_root)) Directory.Delete(_root, recursive: true);
    }

    private string SteamDirectory => Path.Combine(_root, "steam");
    private string SnapshotDirectory => Path.Combine(_root, "snapshots");

    private void WriteProfile(params SteamProfileApp[] apps) => new SteamProfileBuilder(SteamDirectory).Add(apps).Write();

    private SteamVdfFallback CreateReader() => new(SteamDirectory, new DefaultFileAccessor(), new ValveTextVdfParser(), new ValveBinaryVdfParser());

    private SteamLibraryProvider CreateProvider(SteamVdfFallback? reader = null)
    {
        reader ??= CreateReader();
        var locator = new LocatorStub(SteamDirectory);
        var cache = new SteamAppManifestCache(locator, new SteamClientAdapter.SteamClientAdapter(new DefaultNativeLibraryLoader(), reader), reader, new ValveTextVdfParser());
        return new SteamLibraryProvider(cache, locator, reader);
    }

    /// <summary>Returns when the service has finished its work in the background, so its files are free again.</summary>
    private async Task<IReadOnlyList<GameEntry>> SynchronizeAsync(FamilyStub family, IGameLibraryService? local = null)
    {
        var reader = CreateReader();
        using var service = new CatalogLibraryService(local ?? new CombinedGameLibraryService([CreateProvider(reader)]), reader, new CatalogStub(), family, SnapshotDirectory);
        service.NetworkEnabled = false;
        IReadOnlyList<GameEntry> latest = [];
        var idle = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        service.SnapshotChanged += (_, snapshot) => latest = snapshot.Games;
        var busy = false;
        service.StatusChanged += (_, _) =>
        {
            if (service.Status.IsBusy) busy = true;
            else if (busy) idle.TrySetResult();
        };
        await service.GetLibraryAsync();
        await idle.Task.WaitAsync(TimeSpan.FromSeconds(10));
        return latest;
    }

    private sealed class LocatorStub(string root) : ISteamLibraryLocator
    {
        public IReadOnlyList<string> GetLibraryFolders() => [root];
        public void Refresh() { }
    }

    private sealed class EmptyLibrary : IGameLibraryService
    {
        public Task<IReadOnlyList<GameEntry>> GetLibraryAsync(CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyList<GameEntry>>([]);
    }

    private sealed class ProviderStub(GameEntry game) : IGameLibraryProvider
    {
        public Storefront Storefront => Storefront.Steam;
        public Task<IReadOnlyCollection<GameEntry>> GetLibraryAsync(CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyCollection<GameEntry>>([game]);
    }

    private sealed class CatalogStub : ISteamCatalogService
    {
        public Task<IReadOnlyDictionary<uint, CatalogLookupResult>> EnrichAsync(IEnumerable<uint> appIds, string language = "english",
            CatalogNetworkMode mode = CatalogNetworkMode.Offline, IProgress<CatalogProgress>? progress = null, CancellationToken cancellationToken = default)
            => Task.FromResult<IReadOnlyDictionary<uint, CatalogLookupResult>>(new Dictionary<uint, CatalogLookupResult>());
    }

    private sealed class FamilyStub : ISteamFamilySessionService
    {
        public IReadOnlyList<FamilyApp> Apps { get; init; } = [];
        public SteamSessionIdentity? CurrentIdentity { get; init; }
        public Task<SteamSessionIdentity> LoginWithQrAsync(IProgress<SteamLoginProgress>? progress = null, CancellationToken cancellationToken = default) => throw new NotSupportedException();
        public Task LogoutAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
        public Task<FamilySnapshot> GetFamilySnapshotAsync(ulong steamId, string language = "english", CatalogNetworkMode mode = CatalogNetworkMode.Offline, CancellationToken cancellationToken = default)
            => Task.FromResult(new FamilySnapshot { SteamId = steamId, Language = language, Status = FamilySnapshotStatus.Success, HasFamily = Apps.Count > 0, Apps = Apps });
    }
}
