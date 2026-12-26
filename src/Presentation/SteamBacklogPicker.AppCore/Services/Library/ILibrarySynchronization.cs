using Domain;

namespace SteamBacklogPicker.UI.Services.Library;

/// <summary>What is happening to the library. Each name completes a "Sync_" text.</summary>
public enum SyncStage
{
    LocalOnly,
    Reading,
    LocalLoaded,
    /// <summary>Some games still lack a name or a type.</summary>
    Names,
    /// <summary>Whatever Steam could complete is there. It is only asked again about what is already known.</summary>
    Confirming,
    Ready,
    Partial,
    Connecting,
    Waiting,
    Connected,
    SignedOut,
    Canceled,
}

/// <summary>What went wrong, in terms the player can act on. Each name completes a "Sync_Problem_" text.</summary>
public enum SyncProblem
{
    LoginFailed,
    LoginExpired,
    AccessEnded,
    FamilyUnavailable,
    FamilyOutdated,
    FamilyNotForgotten,
    NamesUnavailable,
    ProfileChanged,
    NetworkChoiceNotSaved,
    Unexpected,
}

public sealed record LibrarySyncStatus(string AccountId = "local", SyncStage Stage = SyncStage.LocalOnly, bool IsBusy = false,
    bool IsConnected = false, string? QrChallengeUrl = null, DateTimeOffset? LastUpdated = null,
    int MissingNames = 0, SyncProblem? Problem = null, int Generation = 0, int NamesDone = 0, int NamesTotal = 0)
{
    public override string ToString() => $"LibrarySyncStatus {{ AccountId = {AccountId}, IsBusy = {IsBusy}, "
        + $"IsConnected = {IsConnected}, QrChallengeUrl = <redacted>, Generation = {Generation} }}";
}

public sealed class LibrarySnapshotEventArgs(IReadOnlyList<GameEntry> games, string accountId, int generation = 0) : EventArgs
{
    public IReadOnlyList<GameEntry> Games { get; } = games;
    public string AccountId { get; } = accountId;
    public int Generation { get; } = generation;
}

/// <summary>
/// Optional live synchronization capability. Every successful load publishes an identity/generation-bound
/// snapshot; consumers must use these events instead of replaying the identity-less GetLibraryAsync result.
/// Events can arrive on worker threads and must be checked against Status when dispatched to the UI.
/// </summary>
public interface ILibrarySynchronization
{
    event EventHandler<LibrarySnapshotEventArgs>? SnapshotChanged;
    event EventHandler? StatusChanged;
    LibrarySyncStatus Status { get; }
    bool NetworkEnabled { get; set; }
    string Language { get; set; }
    Task ConnectAsync(CancellationToken cancellationToken = default);
    Task DisconnectAsync(CancellationToken cancellationToken = default);
    void CancelSynchronization();
}
