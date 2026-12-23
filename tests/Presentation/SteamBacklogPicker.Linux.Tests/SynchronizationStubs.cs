using Domain;
using SteamBacklogPicker.UI.Services.Library;
using SteamCatalog;

namespace SteamBacklogPicker.Linux.Tests;

/// <summary>A store that knows nothing.</summary>
internal sealed class CatalogStub : ISteamCatalogService
{
    public Task<IReadOnlyDictionary<uint, CatalogLookupResult>> EnrichAsync(IEnumerable<uint> appIds, string language = "english",
        CatalogNetworkMode mode = CatalogNetworkMode.Offline, IProgress<CatalogProgress>? progress = null, CancellationToken cancellationToken = default)
        => Task.FromResult<IReadOnlyDictionary<uint, CatalogLookupResult>>(new Dictionary<uint, CatalogLookupResult>());
}

/// <summary>Answers about the family without Steam.</summary>
internal sealed class FamilyStub : ISteamFamilySessionService
{
    private readonly FamilySnapshot _snapshot;

    public FamilyStub(params FamilyApp[] apps)
        : this(new FamilySnapshot { Status = FamilySnapshotStatus.Success, HasFamily = apps.Length > 0, Apps = apps })
    {
    }

    public FamilyStub(FamilySnapshot snapshot) => _snapshot = snapshot;

    public SteamSessionIdentity? CurrentIdentity { get; init; }

    public Task<SteamSessionIdentity> LoginWithQrAsync(IProgress<SteamLoginProgress>? progress = null, CancellationToken cancellationToken = default) => throw new NotSupportedException();

    public Task LogoutAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;

    public Task<FamilySnapshot> GetFamilySnapshotAsync(ulong steamId, string language = "english", CatalogNetworkMode mode = CatalogNetworkMode.Offline, CancellationToken cancellationToken = default)
        => Task.FromResult(_snapshot with { SteamId = steamId, Language = language });
}

internal static class SynchronizationExtensions
{
    /// <summary>Reads the library and returns its last state, when the service has finished its work in the background and its files are free again.</summary>
    public static async Task<IReadOnlyList<GameEntry>> SynchronizeAsync(this CatalogLibraryService service)
    {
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
}
