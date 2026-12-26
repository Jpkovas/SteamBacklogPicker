using Domain;
using SteamBacklogPicker.UI.Services.Library;
using SteamCatalog;

namespace SteamBacklogPicker.Linux.Tests;

/// <summary>A store that only knows the names it is given.</summary>
internal sealed class CatalogStub : ISteamCatalogService
{
    public IReadOnlyDictionary<uint, string> Names { get; init; } = new Dictionary<uint, string>();

    /// <summary>Keeps the questions about an app waiting until it completes. What is already known needs no question.</summary>
    public Func<uint, Task> Ready { get; init; } = _ => Task.CompletedTask;

    public async Task<IReadOnlyDictionary<uint, CatalogLookupResult>> EnrichAsync(IEnumerable<uint> appIds, string language = "english",
        CatalogNetworkMode mode = CatalogNetworkMode.Offline, IProgress<CatalogProgress>? progress = null, CancellationToken cancellationToken = default)
    {
        var results = new Dictionary<uint, CatalogLookupResult>();
        if (mode == CatalogNetworkMode.Offline) return results;
        foreach (var id in appIds)
        {
            await Ready(id).WaitAsync(cancellationToken);
            if (Names.TryGetValue(id, out var name))
                results[id] = new(id, CatalogLookupStatus.Found, new CatalogItem { AppId = id, Name = name, Language = language, ProductType = "game" });
        }
        return results;
    }
}

/// <summary>Answers about the family without Steam.</summary>
internal sealed class FamilyStub : ISteamFamilySessionService
{
    private readonly FamilySnapshot _snapshot;
    private SteamSessionIdentity? _identity;

    public FamilyStub(params FamilyApp[] apps)
        : this(new FamilySnapshot { Status = FamilySnapshotStatus.Success, HasFamily = apps.Length > 0, Apps = apps })
    {
    }

    public FamilyStub(FamilySnapshot snapshot) => _snapshot = snapshot;

    public SteamSessionIdentity? CurrentIdentity { get => _identity; init => _identity = value; }

    /// <summary>What happens after the player asks for a code.</summary>
    public Func<SteamSessionIdentity>? Login { get; init; }

    /// <summary>Keeps every question to Steam waiting until it completes. What is already known needs no question.</summary>
    public Task Ready { get; set; } = Task.CompletedTask;

    public async Task<SteamSessionIdentity> LoginWithQrAsync(IProgress<SteamLoginProgress>? progress = null, CancellationToken cancellationToken = default)
    {
        await Task.Yield();
        progress?.Report(new SteamLoginProgress(SteamLoginStage.AwaitingQrApproval, "https://s.team/q/1/fixture"));
        return _identity = Login?.Invoke() ?? throw new NotSupportedException();
    }

    public Task LogoutAsync(CancellationToken cancellationToken = default)
    {
        _identity = null;
        return Task.CompletedTask;
    }

    public async Task<FamilySnapshot> GetFamilySnapshotAsync(ulong steamId, string language = "english", CatalogNetworkMode mode = CatalogNetworkMode.Offline, CancellationToken cancellationToken = default)
    {
        if (mode == CatalogNetworkMode.Online) await Ready.WaitAsync(cancellationToken);
        return _snapshot with { SteamId = steamId, Language = language };
    }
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
