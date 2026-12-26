using Domain;
using SteamBacklogPicker.UI.Services.Export;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel
{
    private ILibraryExportDestination _exportDestination = null!;
    private bool _isExporting;

    public AsyncRelayCommand ExportCsvCommand { get; private set; } = null!;
    public AsyncRelayCommand ExportJsonCommand { get; private set; } = null!;

    public bool IsExporting
    {
        get => _isExporting;
        private set
        {
            if (!SetProperty(ref _isExporting, value)) return;
            RaiseExportCanExecuteChanged();
        }
    }

    private void InitializeExport(ILibraryExportDestination destination)
    {
        _exportDestination = destination;
        ExportCsvCommand = new AsyncRelayCommand(() => ExportLibraryAsync(LibraryExportFormat.Csv), CanExportLibrary);
        ExportJsonCommand = new AsyncRelayCommand(() => ExportLibraryAsync(LibraryExportFormat.Json), CanExportLibrary);
    }

    /// <summary>While the list is being completed, the file could miss the family or a name without telling anyone.</summary>
    public bool IsExportWaiting => IsConnecting || _synchronization?.Status is { IsBusy: true, Stage: not SyncStage.Confirming };

    private bool CanExportLibrary() => !_vmDisposed && !IsExporting && !IsExportWaiting && _library.Count > 0;

    private void RaiseExportCanExecuteChanged()
    {
        ExportCsvCommand?.RaiseCanExecuteChanged();
        ExportJsonCommand?.RaiseCanExecuteChanged();
    }

    /// <summary>Exports every known game regardless of the active filters or backlog state.</summary>
    public async Task ExportLibraryAsync(LibraryExportFormat format)
    {
        if (!CanExportLibrary()) return;

        // Snapshot on the UI thread: the library and backlog can change while the dialog is open.
        var games = _library.ToArray();
        var account = _accountId;
        var statuses = new Dictionary<GameIdentifier, BacklogStatus>();
        foreach (var game in games)
        {
            statuses[game.Id] = game.SteamAppId is uint id ? _backlog.GetStatus(account, id) : BacklogStatus.None;
        }

        var token = _lifetime.Token;
        IsExporting = true;
        try
        {
            var fileName = LibraryExporter.SuggestFileName(format, DateTimeOffset.Now);
            var target = await _exportDestination.OpenAsync(fileName, format, token).ConfigureAwait(true);
            if (_vmDisposed) return;
            if (target is null)
            {
                SetStatus(loc => loc.GetString("Workspace_ExportCanceled"));
                return;
            }

            await using (target.Stream.ConfigureAwait(true))
            {
                await Task.Run(() => LibraryExporter.WriteAsync(target.Stream, format, games,
                    game => statuses.TryGetValue(game.Id, out var status) ? status : BacklogStatus.None,
                    account, DateTimeOffset.UtcNow, token), token).ConfigureAwait(true);
            }

            if (_vmDisposed) return;
            var count = games.Length;
            var location = target.DisplayName;
            SetStatus(loc => loc.GetString("Workspace_ExportDone", loc.FormatGameCount(count), location));
        }
        catch (OperationCanceledException)
        {
            if (!_vmDisposed) SetStatus(loc => loc.GetString("Workspace_ExportCanceled"));
        }
        catch (Exception ex)
        {
            if (!_vmDisposed)
            {
                var message = ex.Message;
                SetStatus(loc => loc.GetString("Workspace_ExportFailed", message));
            }
        }
        finally
        {
            if (!_vmDisposed) IsExporting = false;
        }
    }
}
