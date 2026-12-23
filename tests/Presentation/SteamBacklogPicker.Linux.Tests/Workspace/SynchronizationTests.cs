using System.Text.Json;
using Avalonia.Headless.XUnit;
using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Export;
using SteamBacklogPicker.UI.Services.Library;
using SteamCatalog;
using SteamClientAdapter;
using WorkspaceTestUtilities;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

/// <summary>What the player reads and can do while the library is being completed.</summary>
public sealed class SynchronizationTests : IDisposable
{
    private const ulong Account = 76561198000000001;

    private static readonly SteamSessionIdentity Me = new(Account, "me");

    private static readonly FamilyApp Borrowed = new() { AppId = 20, Name = "Borrowed", ProductType = "game", Access = FamilyAppAccess.Shared };

    private readonly string _directory = Path.Combine(Path.GetTempPath(), "sbp-synchronization-" + Guid.NewGuid().ToString("N"));

    [Theory]
    [InlineData("en-US", SteamLoginException.ExpiredCode, "Nobody approved the code in time. Get another one and try again.")]
    [InlineData("pt-BR", SteamLoginException.ExpiredCode, "Ninguém aprovou o código a tempo. Gere outro e tente de novo.")]
    [InlineData("en-US", "steam_login_failed", "Steam did not complete the connection. Try again.")]
    [InlineData("pt-BR", "steam_logon_result_5", "O Steam não concluiu a conexão. Tente de novo.")]
    public async Task Connect_ShouldSayInWordsWhyItFailed(string language, string code, string expected)
    {
        using var app = Open(new FamilyStub { Login = () => throw new SteamLoginException(code) }, language);
        await app.LoadAsync();
        var status = app.ViewModel.StatusMessage;

        app.ViewModel.ConnectSteamCommand.Execute(null);
        await WorkspaceFixture.WaitUntilAsync(() => app.ViewModel.SyncError is not null && app.ViewModel.ConnectSteamCommand.CanExecute(null));

        app.ViewModel.SyncError.Should().Be(expected);
        app.ViewModel.SyncSummary.Should().Be(app.Workspace.Localization.GetString("Sync_LocalOnly"), "nothing is connecting any more");
        app.ViewModel.StatusMessage.Should().Be(status);
        app.ViewModel.HasQrChallenge.Should().BeFalse();
        app.ViewModel.IsConnecting.Should().BeFalse();
    }

    [Theory]
    [InlineData(FamilySnapshotStatus.Success, true, "The family list is from the last connection. Connect the account to confirm what is yours and what is the family's.")]
    [InlineData(FamilySnapshotStatus.Revoked, false, "Steam ended this connection. Connect the account again.")]
    [InlineData(FamilySnapshotStatus.Error, false, "Steam did not answer about the family. Try to sync again in a moment.")]
    public async Task SyncError_ShouldFollowTheLanguage(FamilySnapshotStatus answer, bool isStale, string expected)
    {
        using var app = Open(new FamilyStub(new FamilySnapshot { Status = answer, HasFamily = true, IsStale = isStale, ErrorCode = "steam_family_result_2" }));
        await app.LoadAsync();

        app.ViewModel.SyncError.Should().Be(expected);
        app.ViewModel.SyncSummary.Should().Be("Partial refresh. What was already known has been preserved.");

        await app.Workspace.ChangeLanguageAsync("pt-BR");
        await app.IdleAsync();

        app.ViewModel.SyncError.Should().NotBeNullOrEmpty().And.NotBe(expected).And.NotContain("_");
        app.ViewModel.SyncSummary.Should().Be("Atualização parcial. O que já se sabia foi preservado.");
    }

    // On the interface thread, where everything that Steam said before the end of the command has already arrived.
    [AvaloniaFact]
    public async Task Refresh_ShouldKeepTheFamilyInPlaceWhileSteamAnswers()
    {
        var family = new FamilyStub(Borrowed) { CurrentIdentity = Me };
        using var app = Open(family);
        await app.LoadAsync();
        app.ViewModel.SelectGameCommand.Execute(app.Workspace.Card(20));
        var answer = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        family.Ready = answer.Task;

        app.ViewModel.RefreshCommand.Execute(null);
        await WorkspaceFixture.WaitUntilAsync(() => app.ViewModel.RefreshCommand.CanExecute(null));

        app.ViewModel.IsSyncBusy.Should().BeTrue();
        app.Workspace.Titles().Should().Equal("Borrowed", "Mine");
        app.ViewModel.SelectedGame.Title.Should().Be("Borrowed");

        answer.SetResult();
        await app.IdleAsync();
        app.ViewModel.SelectedGame.Title.Should().Be("Borrowed");
    }

    [Fact]
    public async Task Export_ShouldWaitForTheFamily()
    {
        var answer = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var family = new FamilyStub(Borrowed) { CurrentIdentity = Me, Ready = answer.Task };
        var destination = new MemoryDestination();
        using var app = Open(family, destination: destination);
        await app.ViewModel.InitializeAsync();
        await WorkspaceFixture.WaitUntilAsync(() => app.ViewModel.HasLibrary);

        app.ViewModel.IsSyncBusy.Should().BeTrue();
        app.ViewModel.ExportCsvCommand.CanExecute(null).Should().BeFalse();
        await app.ViewModel.ExportLibraryAsync(LibraryExportFormat.Json);
        destination.Written.Should().BeEmpty("a file without the family would look complete");

        var canExport = false;
        app.ViewModel.ExportJsonCommand.CanExecuteChanged += (_, _) => canExport = app.ViewModel.ExportJsonCommand.CanExecute(null);
        answer.SetResult();
        await WorkspaceFixture.WaitUntilAsync(() => canExport);
        await app.ViewModel.ExportLibraryAsync(LibraryExportFormat.Json);

        using var document = JsonDocument.Parse(destination.Written);
        document.RootElement.GetProperty("games").EnumerateArray().Select(game => (game.GetProperty("title").GetString(), game.GetProperty("ownership").GetString()))
            .Should().BeEquivalentTo([("Mine", "Owned"), ("Borrowed", "FamilyShared")]);
    }

    // On the interface thread, where everything arrives in order.
    [AvaloniaFact]
    public async Task Export_ShouldWaitForMissingNamesOnly()
    {
        var missing = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var known = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var destination = new MemoryDestination();
        using var app = Open(new FamilyStub(Borrowed with { Name = "" }) { CurrentIdentity = Me }, destination: destination,
            catalog: new CatalogStub { Names = new Dictionary<uint, string> { [20] = "Borrowed" }, Ready = id => (id == 20 ? missing : known).Task });
        await app.ViewModel.InitializeAsync();
        await WorkspaceFixture.WaitUntilAsync(() => app.ViewModel.SyncSummary == "Updating names and details: 0 of 1");

        app.ViewModel.IsExportWaiting.Should().BeTrue();
        app.ViewModel.ExportJsonCommand.CanExecute(null).Should().BeFalse();

        var announced = new List<string?>();
        app.ViewModel.PropertyChanged += (_, change) => announced.Add(change.PropertyName);
        var canExport = false;
        app.ViewModel.ExportJsonCommand.CanExecuteChanged += (_, _) => canExport = app.ViewModel.ExportJsonCommand.CanExecute(null);
        missing.SetResult();
        await WorkspaceFixture.WaitUntilAsync(() => canExport);

        app.ViewModel.IsSyncBusy.Should().BeTrue("Steam is still being asked about what is already known");
        app.ViewModel.IsExportWaiting.Should().BeFalse();
        announced.Should().Contain(nameof(app.ViewModel.IsExportWaiting));
        app.ViewModel.SyncSummary.Should().Be("The list is complete. Checking names and details: 0 of 1");
        await app.ViewModel.ExportLibraryAsync(LibraryExportFormat.Json);
        using (var document = JsonDocument.Parse(destination.Written))
        {
            document.RootElement.GetProperty("games").EnumerateArray().Select(game => game.GetProperty("title").GetString())
                .Should().BeEquivalentTo("Mine", "Borrowed");
        }

        known.SetResult();
        await app.IdleAsync();
        app.ViewModel.SyncSummary.Should().Be("Library ready. Steam confirms access and availability when opening.");
    }

    [Fact]
    public async Task Export_ShouldBePossibleAfterGivingUpOnTheSynchronization()
    {
        using var app = Open(new FamilyStub { CurrentIdentity = Me, Ready = new TaskCompletionSource().Task });
        await app.ViewModel.InitializeAsync();
        await WorkspaceFixture.WaitUntilAsync(() => app.ViewModel.HasLibrary);
        app.ViewModel.ExportCsvCommand.CanExecute(null).Should().BeFalse();

        app.ViewModel.CancelSyncCommand.Execute(null);

        app.ViewModel.ExportCsvCommand.CanExecute(null).Should().BeTrue();
        app.ViewModel.SyncSummary.Should().Be("Synchronization cancelled. Local data preserved.");
    }

    [Fact]
    public async Task NetworkEnabled_ShouldCompleteTheLibraryAtOnce()
    {
        var family = new FamilyStub();
        using var app = Open(family);
        await app.LoadAsync();
        app.ViewModel.SyncSummary.Should().Be("Library ready. Steam confirms access and availability when opening.");

        app.ViewModel.NetworkEnabled = false;
        await app.IdleAsync();
        app.ViewModel.SyncSummary.Should().Be("Local mode: using what is already on this computer.");
        app.ViewModel.VisibleGames.Should().ContainSingle();

        app.ViewModel.NetworkEnabled = true;
        await app.IdleAsync();
        app.ViewModel.SyncSummary.Should().Be("Library ready. Steam confirms access and availability when opening.");
    }

    public void Dispose()
    {
        if (Directory.Exists(_directory)) Directory.Delete(_directory, recursive: true);
    }

    private App Open(FamilyStub family, string language = "en-US", ILibraryExportDestination? destination = null, CatalogStub? catalog = null)
        => new(family, language, destination, catalog ?? new CatalogStub(), _directory);

    /// <summary>The shared workspace over the real synchronization, with an invented Steam.</summary>
    private sealed class App : IDisposable
    {
        private CatalogLibraryService? _service;

        public App(FamilyStub family, string language, ILibraryExportDestination? destination, CatalogStub catalog, string directory)
        {
            Workspace = new WorkspaceFixture([WorkspaceFixture.Game(10, "Mine")], language, null,
                local => _service = new CatalogLibraryService(local, new ProfileStub(), catalog, family, directory), destination);
        }

        public WorkspaceFixture Workspace { get; }

        public UI.ViewModels.MainViewModel ViewModel => Workspace.ViewModel;

        public async Task LoadAsync()
        {
            await ViewModel.InitializeAsync();
            await IdleAsync();
        }

        public Task IdleAsync() => WorkspaceFixture.WaitUntilAsync(() => ViewModel.RefreshCommand.CanExecute(null) && !ViewModel.IsRefreshing && !ViewModel.IsSyncBusy);

        public void Dispose()
        {
            Workspace.Dispose();
            _service?.Dispose();
        }
    }

    private sealed class ProfileStub : ISteamVdfFallback
    {
        public string? GetCurrentUserSteamId() => Account.ToString(System.Globalization.CultureInfo.InvariantCulture);
        public IReadOnlyCollection<uint> GetInstalledAppIds() => [];
        public bool IsSubscribedFromFamilySharing(uint appId) => false;
        public IReadOnlyDictionary<uint, SteamAppDefinition> GetKnownApps() => new Dictionary<uint, SteamAppDefinition>();
        public IReadOnlyList<SteamCollectionDefinition> GetCollections() => [];
    }

    private sealed class MemoryDestination : ILibraryExportDestination
    {
        private readonly MemoryStream _stream = new();

        public byte[] Written => _stream.ToArray();

        public Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken = default)
            => Task.FromResult<LibraryExportTarget?>(new LibraryExportTarget(_stream, "memory"));
    }
}
