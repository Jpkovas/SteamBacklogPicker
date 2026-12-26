using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using SteamBacklogPicker.UI.Services.Export;
using SteamBacklogPicker.UI.Services.GameArt;
using SteamBacklogPicker.UI.Services.Launch;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Notifications;
using SteamBacklogPicker.UI.Services.Preferences;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel : ObservableObject, IDisposable
{
    private readonly ISelectionEngine _selectionEngine;
    private readonly IGameLibraryService _libraryService;
    private readonly IGameArtLocator _artLocator;
    private readonly IToastNotificationService _toastNotificationService;
    private readonly IGameLaunchService _gameLaunchService;
    private readonly ILocalizationService _localizationService;
    private readonly List<GameEntry> _library = new();
    private readonly GameDetailsViewModel _emptyGame;
    private int _eligibleGameCount;
    private GameDetailsViewModel _selectedGame;
    private bool _isDrawing;
    private Func<ILocalizationService, string>? _statusFactory;
    private string _statusMessage = string.Empty;
    private readonly Func<ProcessStartInfo, Process?> _processStarter;
    private readonly UserPreferencesStore _userPreferences;
    private readonly TimeProvider _timeProvider;
    private readonly GameTextFormatter _text;
    private GameEntry? _selectedGameEntry;

    public MainViewModel(
        ISelectionEngine selectionEngine,
        IGameLibraryService libraryService,
        IGameArtLocator artLocator,
        IToastNotificationService toastNotificationService,
        ILocalizationService localizationService,
        IGameLaunchService gameLaunchService,
        Func<ProcessStartInfo, Process?>? processStarter = null,
        BacklogStore? backlogStore = null,
        ILibraryExportDestination? exportDestination = null,
        UserPreferencesStore? userPreferences = null,
        TimeProvider? timeProvider = null)
    {
        _selectionEngine = selectionEngine ?? throw new ArgumentNullException(nameof(selectionEngine));
        _libraryService = libraryService ?? throw new ArgumentNullException(nameof(libraryService));
        _artLocator = artLocator ?? throw new ArgumentNullException(nameof(artLocator));
        _toastNotificationService = toastNotificationService ?? throw new ArgumentNullException(nameof(toastNotificationService));
        _localizationService = localizationService ?? throw new ArgumentNullException(nameof(localizationService));
        _gameLaunchService = gameLaunchService ?? throw new ArgumentNullException(nameof(gameLaunchService));
        _processStarter = processStarter ?? Process.Start;
        _userPreferences = userPreferences ?? new UserPreferencesStore();
        _timeProvider = timeProvider ?? TimeProvider.System;
        _text = new GameTextFormatter(_localizationService, StoreVocabulary.Default);

        _localizationService.LanguageChanged += OnLanguageChanged;

        Preferences = new SelectionPreferencesViewModel(_selectionEngine, _localizationService);
        Preferences.PreferencesChanged += OnPreferencesChanged;

        _emptyGame = GameDetailsViewModel.CreateEmpty(_localizationService);
        _selectedGame = _emptyGame;

        RefreshCommand = new AsyncRelayCommand(RefreshLibraryAsync);
        DrawCommand = new AsyncRelayCommand(DrawAsync, () => DrawableGameCount > 0);
        LaunchCommand = new RelayCommand(LaunchGame, () => SelectedGame.CanLaunch);
        InstallCommand = new RelayCommand(InstallGame, () => SelectedGame.CanInstall);
        OpenStoreCommand = new RelayCommand(() => RunSelectedAction(options => options.Store, "GameLaunch_ActionUnavailable"), () => SelectedGame.CanOpenStore);
        OpenInSteamCommand = new RelayCommand(() => RunSelectedAction(options => options.Library, "GameLaunch_ActionUnavailable"), () => SelectedGame.CanOpenLibrary);
        ChangeLanguageCommand = new RelayCommand(ChangeLanguage);

        InitializeWorkspace(backlogStore ?? new BacklogStore());
        InitializeDrawing();
        InitializeInsights();
        InitializeDuel();
        InitializeExport(exportDestination ?? new DocumentsLibraryExportDestination());

        SetStatus(loc => loc.GetString("Status_LoadingLibrary"));
    }

    public SelectionPreferencesViewModel Preferences { get; }

    public AsyncRelayCommand DrawCommand { get; }
    public AsyncRelayCommand RefreshCommand { get; }

    public RelayCommand LaunchCommand { get; }

    public RelayCommand InstallCommand { get; }

    /// <summary>Opens the store page of the selected game in the Steam client.</summary>
    public RelayCommand OpenStoreCommand { get; }

    /// <summary>Shows the selected game in the library of the Steam client.</summary>
    public RelayCommand OpenInSteamCommand { get; }

    public RelayCommand ChangeLanguageCommand { get; }

    public string CurrentLanguage => _localizationService.CurrentLanguage;

    private DateTimeOffset Now => _timeProvider.GetLocalNow();

    public GameDetailsViewModel SelectedGame
    {
        get => _selectedGame;
        private set
        {
            if (ReferenceEquals(_selectedGame, value))
            {
                return;
            }

            _selectedGame = value;

            OnPropertyChanged();
            RaiseGameActionsChanged();
            OnPropertyChanged(nameof(HasSelection));
            NotifySelectionChanged();
        }
    }

    public string StatusMessage
    {
        get => _statusMessage;
        set => SetProperty(ref _statusMessage, value);
    }

    public bool HasSelection => !ReferenceEquals(SelectedGame, _emptyGame);

    public bool IsDrawing
    {
        get => _isDrawing;
        private set => SetProperty(ref _isDrawing, value);
    }

    public async Task InitializeAsync()
    {
        if (_vmDisposed || _initialized) return;
        _initialized = true;
        _uiContext = System.Threading.SynchronizationContext.Current;
        await RefreshLibraryAsync().ConfigureAwait(true);
    }

    private async Task RefreshLibraryAsync()
    {
        if (_vmDisposed || IsRefreshing) return;
        IsRefreshing = true;
        try
        {
            do
            {
                _refreshAgain = false;
                await ReadLibraryAsync().ConfigureAwait(true);
            }
            while (_refreshAgain && !_vmDisposed);
        }
        finally
        {
            if (!_vmDisposed)
            {
                IsRefreshing = false;
                DrawCommand.RaiseCanExecuteChanged();
            }
        }
    }

    private async Task ReadLibraryAsync()
    {
        SetStatus(loc => loc.GetString("Status_LoadingLibrary"));
        try
        {
            // A provider may expose synchronous file IO behind a Task-returning interface.
            var token = _lifetime.Token;
            var games = await Task.Run(() => _libraryService.GetLibraryAsync(token), token).ConfigureAwait(true);
            if (_vmDisposed) return;
            // Synchronizing providers publish identity/generation-bound events. Their Task result
            // can reach this continuation after a newer account event, so never replay it here.
            if (_synchronization is null) AcceptSnapshot(games, "local");
            LastRefreshError = null;
        }
        catch (OperationCanceledException) { if (!_vmDisposed) SetStatus(loc => loc.GetString("Workspace_Canceled")); }
        catch (Exception ex)
        {
            if (!_vmDisposed)
            {
                LastRefreshError = ex.Message;
                SetStatus(loc => loc.GetString("Workspace_RefreshFailed"));
            }
        }
    }

    private void ApplySelection(GameEntry game)
    {
        PreviewSelection(game);
        var coverPath = SelectedGame.CoverImagePath;
        // Windows may fetch a remote inline image itself. Respect the same network setting
        // as the artwork control instead of bypassing it through a toast notification.
        var toastPath = NetworkEnabled || Uri.TryCreate(coverPath, UriKind.Absolute, out var imageUri) && imageUri.IsFile
            ? coverPath : null;
        _toastNotificationService.ShowGameSelected(game, toastPath);
    }

    private void LaunchGame() => RunSelectedAction(options => options.Launch, "GameLaunch_LaunchUnavailable");

    private void InstallGame() => RunSelectedAction(options => options.Install, "GameLaunch_InstallUnavailable");

    private void RunSelectedAction(Func<GameLaunchOptions, GameLaunchAction> choose, string unavailableKey)
    {
        if (_selectedGameEntry is null)
        {
            HandleActionFailure(_localizationService.GetString("Status_NoGamesFound"));
            return;
        }

        var launchOptions = _gameLaunchService.GetLaunchOptions(_selectedGameEntry);
        SelectedGame.UpdateLaunchOptions(launchOptions);
        RaiseGameActionsChanged();

        var action = choose(launchOptions);
        if (!action.IsSupported)
        {
            HandleActionFailure(action.ErrorMessage);
            return;
        }

        if (action.ProcessStartInfo is null)
        {
            HandleActionFailure(_localizationService.GetString(unavailableKey));
            return;
        }

        TryStartProcess(action.ProcessStartInfo);
    }

    private void RaiseGameActionsChanged()
    {
        LaunchCommand.RaiseCanExecuteChanged();
        InstallCommand.RaiseCanExecuteChanged();
        OpenStoreCommand.RaiseCanExecuteChanged();
        OpenInSteamCommand.RaiseCanExecuteChanged();
    }

    private void TryStartProcess(ProcessStartInfo startInfo)
    {
        try
        {
            _processStarter(startInfo);
        }
        catch (Exception ex)
        {
            SetStatusRaw(ex.Message);
        }
    }

    private void HandleActionFailure(string? message)
    {
        if (string.IsNullOrWhiteSpace(message))
        {
            message = _localizationService.GetString("GameLaunch_ActionUnavailable");
        }

        SetStatusRaw(message);
    }

    private void ResetSelection()
    {
        _selectedGameEntry = null;
        _emptyGame.UpdateLaunchOptions(GameLaunchOptions.Empty);
        if (!ReferenceEquals(SelectedGame, _emptyGame))
        {
            SelectedGame = _emptyGame;
        }
        else
        {
            RaiseGameActionsChanged();
        }
    }

    private void OnPreferencesChanged(object? sender, SelectionPreferences preferences)
    {
        UpdateEligibilitySummary();
        if (Preferences.LastSaveError is { } error) SetStatusRaw(error);
    }

    private IEnumerable<string> GetAvailableCollections()
    {
        return _library
            .SelectMany(game => game.Tags ?? Array.Empty<string>())
            .Where(tag => !string.IsNullOrWhiteSpace(tag))
            .Distinct(StringComparer.OrdinalIgnoreCase);
    }

    private void UpdateEligibilitySummary()
    {
        _libraryVersion++; // A pending draw also has to fit the filters that are effective when it ends.
        _statuses = _backlog.GetStatuses(_accountId);
        IReadOnlyList<GameEntry> eligibleGames;
        try
        {
            eligibleGames = _selectionEngine.FilterGames(FilterWorkspaceGames());
        }
        catch (Exception ex)
        {
            _eligibleGames = Array.Empty<GameEntry>();
            _eligibleGameCount = 0;
            SetStatusRaw(ex.Message);
            UpdateDrawModes();
            return;
        }

        _eligibleGames = eligibleGames;
        _eligibleGameCount = eligibleGames.Count;
        UpdateDrawModes();
        PopulateCards(OrderForDisplay(eligibleGames));
        var total = _library.Count;

        if (!ReferenceEquals(SelectedGame, _emptyGame) &&
            !eligibleGames.Any(game => game.Id == SelectedGame.Id))
        {
            ResetSelection();
        }

        if (total == 0)
        {
            SetStatus(loc => loc.GetString("Status_NoGamesFound"));
        }
        else if (_eligibleGameCount == 0)
        {
            SetStatus(loc => loc.GetString("Status_NoMatches", loc.FormatGameCount(total)));
        }
        else if (_eligibleGameCount == total)
        {
            SetStatus(loc => loc.GetString(
                CountSensitiveStatusKey("Status_AllEligible", total),
                loc.FormatGameCount(total)));
        }
        else
        {
            SetStatus(loc => loc.GetString(
                CountSensitiveStatusKey("Status_FilteredCount", _eligibleGameCount),
                loc.FormatGameCount(_eligibleGameCount),
                loc.FormatGameCount(total)));
        }

        NotifyLibraryChanged();
    }

    private void ChangeLanguage(object? parameter)
    {
        if (parameter is not string languageCode || !_localizationService.SupportedLanguages.Contains(languageCode, StringComparer.OrdinalIgnoreCase))
        {
            return;
        }

        _localizationService.SetLanguage(languageCode);
        SavePreference(preferences => preferences with { Language = _localizationService.CurrentLanguage });
    }

    /// <summary>Interface preferences always take effect, even when the disk refuses to keep them.</summary>
    private void SavePreference(Func<UserPreferences, UserPreferences> change)
    {
        if (!_userPreferences.Update(change)) SetStatus(loc => loc.GetString("Settings_PreferenceNotSaved"));
    }

    private void OnLanguageChanged(object? sender, EventArgs e)
    {
        if (_vmDisposed) return;
        _cardCache.Clear();
        _emptyGame.RefreshLocalization();
        SelectedGame.RefreshLocalization();
        Preferences.RefreshLocalization();
        ReapplyStatus();
        OnPropertyChanged(nameof(CurrentLanguage));
        if (_synchronization is not null) _synchronization.Language = CurrentLanguage;
        _refreshAgain = IsRefreshing;
        UpdateEligibilitySummary();
        RefreshHistory();
        NotifyWorkspaceLocalization();
        if (_initialized) RefreshCommand.Execute(null);
    }

    private void SetStatus(Func<ILocalizationService, string> statusFactory)
    {
        _statusFactory = statusFactory ?? throw new ArgumentNullException(nameof(statusFactory));
        StatusMessage = statusFactory(_localizationService);
    }

    private void SetStatusRaw(string message)
    {
        _statusFactory = null;
        StatusMessage = message;
    }

    private static string CountSensitiveStatusKey(string prefix, int count)
        => count == 1 ? $"{prefix}_Singular" : $"{prefix}_Plural";

    private void ReapplyStatus()
    {
        if (_statusFactory is null)
        {
            return;
        }

        StatusMessage = _statusFactory(_localizationService);
    }
}
