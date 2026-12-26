using System.Collections.ObjectModel;
using System.Threading;
using System.Windows.Input;
using Domain;
using Domain.Selection;
using SteamCatalog;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Preferences;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel
{
    private readonly CancellationTokenSource _lifetime = new();
    private readonly HashSet<GameIdentifier> _drawnCycle = new();
    private SynchronizationContext? _uiContext;
    private ILibrarySynchronization? _synchronization;
    private BacklogStore _backlog = null!;
    private string _accountId = "local";
    private bool _initialized, _isRefreshing, _isConnecting;
    // A new language or network mode stops the read in progress. Without another one the library would stay as it was.
    private bool _refreshAgain;
    private volatile bool _vmDisposed;
    private int _libraryVersion, _installedCount, _familyCount, _missingNameCount;
    private readonly Dictionary<GameIdentifier, LibraryCardViewModel> _cardCache = new();
    private readonly LibrarySearchIndex _search = new(StoreVocabulary.Default);
    private CardContent _cardContent = null!;
    private Dictionary<GameIdentifier, GameEntry> _gamesById = new();
    private IReadOnlyList<LibraryCardViewModel> _suggestionCandidates = Array.Empty<LibraryCardViewModel>();
    private string? _lastRefreshError;
    private string _searchText = "", _activePage = "discover", _ownershipFilter = "all", _backlogFilter = "active";
    private bool _avoidRepeats = true, _advancedFilters;
    private IReadOnlyList<LibraryCardViewModel> _visibleGames = Array.Empty<LibraryCardViewModel>();
    private IReadOnlyList<LibraryCardViewModel> _suggestions = Array.Empty<LibraryCardViewModel>();
    private (string Account, uint Id, BacklogStatus Previous)? _undo;
    private CancellationTokenSource? _loginCancellation;

    public RelayCommand NavigateCommand { get; private set; } = null!;
    public RelayCommand SelectGameCommand { get; private set; } = null!;
    public RelayCommand SetOwnershipFilterCommand { get; private set; } = null!;
    public RelayCommand SetBacklogFilterCommand { get; private set; } = null!;
    public RelayCommand SetBacklogStatusCommand { get; private set; } = null!;
    public RelayCommand UndoBacklogCommand { get; private set; } = null!;
    public RelayCommand ResetFiltersCommand { get; private set; } = null!;
    public RelayCommand ClearHistoryCommand { get; private set; } = null!;
    public RelayCommand CancelSyncCommand { get; private set; } = null!;
    public AsyncRelayCommand ConnectSteamCommand { get; private set; } = null!;
    public AsyncRelayCommand DisconnectSteamCommand { get; private set; } = null!;

    /// <summary>Order of the library page. Remembered between sessions.</summary>
    public ChoiceList<LibrarySort> SortChoices { get; private set; } = null!;

    /// <summary>Statuses that <see cref="BacklogFilter"/> accepts.</summary>
    public ChoiceList<string> BacklogFilterChoices { get; private set; } = null!;

    public ObservableCollection<HistoryRow> History { get; } = new SnapshotCollection<HistoryRow>();
    public IReadOnlyList<LibraryCardViewModel> VisibleGames => _visibleGames;
    public IReadOnlyList<LibraryCardViewModel> Suggestions => _suggestions;
    public bool HasSuggestions => _suggestions.Count > 0;
    public int TotalGameCount => _library.Count;
    public int EligibleGameCount => _eligibleGameCount;
    public int InstalledGameCount => _installedCount;
    public int FamilyGameCount => _familyCount;
    public int MissingNameCount => _missingNameCount;
    public bool HasNoMatches => !IsRefreshing && _eligibleGameCount == 0;
    public bool HasLibrary => _library.Count > 0;
    public bool HasHistory => History.Count > 0;
    public bool CanUndoBacklog => _undo.HasValue && _undo.Value.Account == _accountId;
    public bool IsDiscoverPage => ActivePage == "discover";
    public bool IsLibraryPage => ActivePage == "library";
    public bool IsHistoryPage => ActivePage == "history";
    public bool IsSettingsPage => ActivePage == "settings";
    public bool IsInsightsPage => ActivePage == "insights";
    public bool IsDuelPage => ActivePage == "duel";
    public bool ShowsFilters => IsDiscoverPage || IsLibraryPage;
    public string ActivePage
    {
        get => _activePage;
        private set
        {
            if (!SetProperty(ref _activePage, value)) return;
            AdvancedFilters = false;
            foreach (var property in new[] { nameof(IsDiscoverPage), nameof(IsLibraryPage), nameof(IsHistoryPage), nameof(IsSettingsPage),
                nameof(IsInsightsPage), nameof(IsDuelPage), nameof(ShowsFilters), nameof(PageTitle), nameof(PageSubtitle) })
                OnPropertyChanged(property);
            // Another game can be selected on other pages, and the result of a duel acts on the selected game.
            if (IsDuelFinished) EndDuel();
            UpdateInsights();
        }
    }
    public string PageTitle => L("Workspace_" + ActivePage);
    public string PageSubtitle => L("Workspace_" + ActivePage + "_Subtitle");
    public string SearchText { get => _searchText; set { if (SetProperty(ref _searchText, value ?? "")) UpdateEligibilitySummary(); } }
    public string OwnershipFilter { get => _ownershipFilter; set { if (SetProperty(ref _ownershipFilter, value)) UpdateEligibilitySummary(); } }
    public string BacklogFilter
    {
        get => _backlogFilter;
        set
        {
            if (!SetProperty(ref _backlogFilter, value)) return;
            BacklogFilterChoices.Select(value);
            UpdateEligibilitySummary();
        }
    }
    public bool AvoidRepeats
    {
        get => _avoidRepeats;
        set
        {
            if (_avoidRepeats == value) return;
            try { _backlog.SetAvoidRepeats(_accountId, value); SetProperty(ref _avoidRepeats, value); }
            catch (Exception ex) { SetStatusRaw(ex.Message); OnPropertyChanged(); }
        }
    }
    public bool AdvancedFilters { get => _advancedFilters; set => SetProperty(ref _advancedFilters, value); }
    public int AdvancedFilterCount
    {
        get
        {
            var filters = _selectionEngine.GetPreferences().Filters;
            return (string.IsNullOrWhiteSpace(filters.RequiredCollection) ? 0 : 1)
                + (filters.ExcludeDeckUnsupported ? 1 : 0)
                + (filters.RequireMacCompatible ? 1 : 0)
                + (filters.IncludedCategories.Count == 1 && filters.IncludedCategories[0] == ProductCategory.Game ? 0 : 1)
                + (filters.Playtime is null ? 0 : 1)
                + (filters.Players == PlayerMode.Any ? 0 : 1)
                + (filters.RequiredGenreId is null && filters.RequiredTagId is null ? 0 : 1)
                + (filters.MinimumReviewPercentage is null ? 0 : 1)
                + (filters.RequiredLanguage is null ? 0 : 1)
                + (filters.RequireControllerSupport ? 1 : 0);
        }
    }
    public bool HasAdvancedFilterCount => AdvancedFilterCount > 0;
    public bool IsRefreshing { get => _isRefreshing; private set { SetProperty(ref _isRefreshing, value); OnPropertyChanged(nameof(HasNoMatches)); } }
    public string? LastRefreshError { get => _lastRefreshError; private set { SetProperty(ref _lastRefreshError, value); OnPropertyChanged(nameof(HasLastRefreshError)); } }
    public bool HasLastRefreshError => !string.IsNullOrEmpty(LastRefreshError);
    public bool IsConnecting { get => _isConnecting; private set { SetProperty(ref _isConnecting, value); OnPropertyChanged(nameof(IsSyncBusy)); OnPropertyChanged(nameof(IsExportWaiting)); } }
    public bool HasSynchronization => _synchronization is not null;
    public bool IsConnected => _synchronization?.Status.IsConnected == true;
    public bool IsSyncBusy => IsConnecting || _synchronization?.Status.IsBusy == true;
    public string? QrChallengeUrl => _synchronization?.Status.QrChallengeUrl;
    public bool HasQrChallenge => !string.IsNullOrWhiteSpace(QrChallengeUrl);
    public string AccountSummary => _accountId == "local" ? L("Workspace_LocalAccount") : L("Workspace_Account") + " " + _accountId;
    public string SyncSummary => _synchronization?.Status switch
    {
        null => L("Workspace_LocalMode"),
        { Stage: SyncStage.Names or SyncStage.Confirming } status
            => _localizationService.GetString("Sync_" + status.Stage, _text.Number(status.NamesDone), _text.Number(status.NamesTotal)),
        var status => L("Sync_" + status.Stage),
    };
    public string? SyncError => _synchronization?.Status.Problem is { } problem ? L("Sync_Problem_" + problem) : null;
    public string LastSyncSummary => _synchronization?.Status.LastUpdated is { } time
        ? L("Workspace_Updated") + " " + time.ToLocalTime().ToString("HH:mm")
        : L("Workspace_LocalCoverage");
    public bool NetworkEnabled
    {
        get => _synchronization?.NetworkEnabled ?? false;
        set
        {
            if (_synchronization is null || _synchronization.NetworkEnabled == value) return;
            _synchronization.NetworkEnabled = value;
            _refreshAgain = IsRefreshing;
            OnPropertyChanged();
            if (_initialized) RefreshCommand.Execute(null);
        }
    }
    public string SelectionReason => _selectedGameEntry switch
    {
        null => "",
        { InstallState: InstallState.Installed } game => L("Workspace_ReasonInstalled") + GameTextFormatter.Separator + OriginOf(game),
        var game => OriginOf(game),
    };
    public string SelectedBacklogLabel => _selectedGameEntry?.SteamAppId is uint id ? StatusLabel(_backlog.GetStatus(_accountId, id)) : "";
    public string EmptyTitle => L(HasLibrary ? "Workspace_NoMatches" : "Workspace_NoLibrary");
    public string EmptyDescription => L(HasLibrary ? "Workspace_NoMatchesHelp" : "Workspace_NoLibraryHelp");

    /// <summary>The way out of an empty page: other filters, or a library in the first place.</summary>
    public ICommand EmptyActionCommand => HasLibrary ? ResetFiltersCommand : RefreshCommand;
    public string EmptyActionLabel => L(HasLibrary ? "Workspace_ClearFilters" : "Workspace_Sync");
    public string LibraryCountSummary => _localizationService.GetString("Workspace_CountSummary", _eligibleGameCount, _library.Count);
    private string L(string key) => _localizationService.GetString(key);

    private void InitializeWorkspace(BacklogStore backlog)
    {
        _backlog = backlog;
        _avoidRepeats = backlog.GetAvoidRepeats(_accountId);
        _cardContent = new CardContent(this);
        SortChoices = new ChoiceList<LibrarySort>(sort =>
        {
            SavePreference(preferences => preferences with { LibrarySort = sort });
            UpdateEligibilitySummary();
        });
        BacklogFilterChoices = new ChoiceList<string>(filter => BacklogFilter = filter);
        RebuildWorkspaceChoices();
        _synchronization = _libraryService as ILibrarySynchronization;
        if (_synchronization is not null)
        {
            _synchronization.Language = CurrentLanguage;
            _synchronization.SnapshotChanged += OnSnapshotChanged;
            _synchronization.StatusChanged += OnSyncStatusChanged;
        }
        NavigateCommand = new RelayCommand(value => { if (value is string page && Pages.Contains(page)) ActivePage = page; });
        SelectGameCommand = new RelayCommand(value =>
        {
            var id = value switch
            {
                LibraryCardViewModel card => card.Entry.Id,
                HistoryRow row => GameIdentifier.ForSteam(row.AppId),
                InsightGame insight => insight.Entry.Id,
                _ => null
            };
            if (id is not null && _gamesById.TryGetValue(id, out var game)) { PreviewSelection(game); ActivePage = "discover"; }
        });
        SetOwnershipFilterCommand = new RelayCommand(value => OwnershipFilter = value as string ?? "all");
        SetBacklogFilterCommand = new RelayCommand(value => BacklogFilter = value as string ?? "active");
        ResetFiltersCommand = new RelayCommand(() => ReplaceFilters(new SelectionFilters(), "active"));
        SetBacklogStatusCommand = new RelayCommand(SetBacklogStatus, _ => HasSelection);
        UndoBacklogCommand = new RelayCommand(UndoBacklog, () => CanUndoBacklog);
        ClearHistoryCommand = new RelayCommand(() =>
        {
            try { _backlog.ClearHistory(_accountId); _drawnCycle.Clear(); RefreshHistory(); _selectionEngine.ClearHistory(); }
            catch (Exception ex) { SetStatusRaw(ex.Message); }
        });
        ConnectSteamCommand = new AsyncRelayCommand(ConnectSteamAsync, () => HasSynchronization && !IsConnected);
        DisconnectSteamCommand = new AsyncRelayCommand(DisconnectSteamAsync, () => IsConnected);
        CancelSyncCommand = new RelayCommand(() =>
        {
            _refreshAgain = false;
            _loginCancellation?.Cancel();
            _synchronization?.CancelSynchronization();
        });
    }

    private void AcceptSnapshot(IReadOnlyList<GameEntry> games, string accountId)
    {
        if (_vmDisposed) return;
        var accountChanged = _accountId != accountId;
        var ordered = games.OrderBy(game => game.Title, StringComparer.CurrentCultureIgnoreCase).ToArray();
        if (!accountChanged && _library.SequenceEqual(ordered))
        {
            // Refresh has already shown "loading". Restore the effective summary even when
            // the ItemsSource can be retained, including an initially empty library.
            UpdateEligibilitySummary();
            return;
        }
        _libraryVersion++;
        if (accountChanged)
        {
            _cardCache.Clear();
            _accountId = accountId; _drawnCycle.Clear(); _undo = null; ResetSelection();
            _avoidRepeats = _backlog.GetAvoidRepeats(accountId);
            _statuses = _backlog.GetStatuses(accountId);
            _lastDraw = null;
            OnPropertyChanged(nameof(AvoidRepeats));
            OnPropertyChanged(nameof(AccountSummary)); OnPropertyChanged(nameof(CanUndoBacklog));
        }
        var previousId = _selectedGameEntry?.Id;
        _library.Clear();
        _library.AddRange(ordered);
        _gamesById = new Dictionary<GameIdentifier, GameEntry>(ordered.Length);
        foreach (var game in ordered) _gamesById.TryAdd(game.Id, game);
        _installedCount = _library.Count(game => game.InstallState == InstallState.Installed);
        _familyCount = _library.Count(game => game.OwnershipType == OwnershipType.FamilyShared);
        _missingNameCount = _library.Count(game => game.Title.StartsWith("App ", StringComparison.Ordinal));
        var identifiers = _library.Select(game => game.Id).ToHashSet();
        foreach (var id in _cardCache.Keys.Where(id => !identifiers.Contains(id)).ToArray()) _cardCache.Remove(id);
        _drawnCycle.IntersectWith(identifiers);
        _search.Retain(identifiers);
        Preferences.UpdateCollections(GetAvailableCollections());
        Preferences.UpdateStoreTerms(_library);
        if (previousId is not null && _library.FirstOrDefault(g => g.Id == previousId) is { } selected) PreviewSelection(selected);
        else if (previousId is not null) ResetSelection();
        UpdateEligibilitySummary();
        if (!HasSelection && (_suggestionCandidates.FirstOrDefault() ?? _visibleGames.FirstOrDefault()) is { } first) PreviewSelection(first.Entry);
        RefreshHistory();
        RefreshDuel(accountChanged);
        InvalidateInsights();
    }

    private IEnumerable<GameEntry> FilterWorkspaceGames()
    {
        var words = LibrarySearchIndex.ParseQuery(SearchText);
        return _library.Where(game =>
        {
            if (_search.Match(game, words, CurrentLanguage) == SearchMatch.None) return false;
            if (OwnershipFilter == "family" && game.OwnershipType != OwnershipType.FamilyShared) return false;
            if (OwnershipFilter == "owned" && game.OwnershipType != OwnershipType.Owned) return false;
            var status = StatusOf(game);
            return BacklogFilter switch
            {
                "all" => true, "want" => status == BacklogStatus.WantToPlay, "playing" => status == BacklogStatus.Playing,
                "completed" => status == BacklogStatus.Completed, "hidden" => status == BacklogStatus.Hidden,
                "later" => status == BacklogStatus.Later,
                _ => status is BacklogStatus.None or BacklogStatus.WantToPlay or BacklogStatus.Playing
            };
        });
    }

    private IReadOnlyList<GameEntry> OrderForDisplay(IReadOnlyList<GameEntry> games)
    {
        var sort = _userPreferences.Current.LibrarySort;
        if (sort != LibrarySort.Title) return LibrarySorter.Sort(games, sort);
        var words = LibrarySearchIndex.ParseQuery(SearchText);
        // The library is already in title order. A search puts matching names before matching studios and tags.
        return words.Count == 0
            ? games
            : games.OrderByDescending(game => _search.Match(game, words, CurrentLanguage)).ToArray();
    }

    private void ReplaceFilters(SelectionFilters filters, string backlogFilter)
    {
        _searchText = ""; _ownershipFilter = "all"; _backlogFilter = backlogFilter;
        BacklogFilterChoices.Select(backlogFilter);
        Preferences.ReplaceFilters(filters);
        OnPropertyChanged(nameof(SearchText)); OnPropertyChanged(nameof(OwnershipFilter)); OnPropertyChanged(nameof(BacklogFilter));
        UpdateEligibilitySummary();
    }

    private void RebuildWorkspaceChoices()
    {
        SortChoices.Replace(
            Enum.GetValues<LibrarySort>().Select(sort => new Choice<LibrarySort>(sort, L("Sort_" + sort))),
            _userPreferences.Current.LibrarySort);
        BacklogFilterChoices.Replace(new Choice<string>[]
        {
            new("active", L("Workspace_Active")),
            new("all", L("Workspace_AllStates")),
            new("want", StatusLabel(BacklogStatus.WantToPlay)),
            new("playing", StatusLabel(BacklogStatus.Playing)),
            new("completed", StatusLabel(BacklogStatus.Completed)),
            new("later", StatusLabel(BacklogStatus.Later)),
            new("hidden", StatusLabel(BacklogStatus.Hidden)),
        }, BacklogFilter);
    }

    private void PopulateCards(IReadOnlyList<GameEntry> games)
    {
        var cards = new LibraryCardViewModel[games.Count];
        for (var index = 0; index < games.Count; index++) cards[index] = CardFor(games[index]);
        if (_visibleGames.SequenceEqual(cards)) return;
        _visibleGames = cards;
        _suggestionCandidates = DailyPicks.Choose(games.Select(CandidateFor), Now, SuggestionCount + 1)
            .Select(candidate => CardFor(candidate.Game)).ToArray();
        OnPropertyChanged(nameof(VisibleGames));
        UpdateSuggestions();
    }

    /// <summary>Reuses the card while nothing about the game changed, so lists keep their rows and scroll position.</summary>
    private LibraryCardViewModel CardFor(GameEntry game)
    {
        var status = StatusOf(game);
        if (_cardCache.TryGetValue(game.Id, out var card) && card.Entry == game && card.Status == status) return card;
        card = new LibraryCardViewModel(game, status, _cardContent);
        _cardCache[game.Id] = card;
        return card;
    }

    private void UpdateSuggestions()
    {
        var suggestions = _suggestionCandidates.Where(card => card.Entry.Id != _selectedGameEntry?.Id).Take(SuggestionCount).ToArray();
        if (_suggestions.SequenceEqual(suggestions)) return;
        _suggestions = suggestions;
        OnPropertyChanged(nameof(Suggestions)); OnPropertyChanged(nameof(HasSuggestions));
    }

    private string ReasonFor(GameEntry game) => game.InstallState == InstallState.Installed ? L("Workspace_ReasonInstalled") : OriginOf(game);
    private string OriginOf(GameEntry game) => L(game.OwnershipType switch
    {
        OwnershipType.FamilyShared => "Workspace_ReasonFamily",
        OwnershipType.Owned => "Workspace_ReasonOwned",
        _ => "Workspace_ReasonLocal",
    });
    private string StatusLabel(BacklogStatus status) => L("Backlog_" + status);

    /// <summary>Statuses in the order menus show them. "None" comes last because it undoes the others.</summary>
    public IReadOnlyList<Choice<BacklogStatus>> StatusChoices => new[]
    {
        BacklogStatus.WantToPlay, BacklogStatus.Playing, BacklogStatus.Completed, BacklogStatus.Later, BacklogStatus.Hidden, BacklogStatus.None,
    }.Select(status => new Choice<BacklogStatus>(status, StatusLabel(status))).ToArray();

    private void PreviewSelection(GameEntry game)
    {
        _selectedGameEntry = game;
        SelectedGame = GameDetailsViewModel.FromGame(game, _artLocator.FindHeroImage(game), _localizationService,
            _gameLaunchService.GetLaunchOptions(game), () => GameFactSheet.Describe(game, _localizationService, _text, Now));
        // The buttons of a finished duel act on the selected game, so the result ends when they differ.
        if (_duel?.Champion is { } champion && champion.Id != game.Id) EndDuel();
    }
    private void SetBacklogStatus(object? value)
    {
        if (_selectedGameEntry is not { } game || value is not string text || !Enum.TryParse<BacklogStatus>(text, out var status)) return;
        SetBacklogStatus(game, status);
    }
    /// <summary>Classifies a game straight from a list, without selecting it.</summary>
    public void SetBacklogStatus(LibraryCardViewModel card, BacklogStatus status)
    {
        ArgumentNullException.ThrowIfNull(card);
        // The card may belong to an account that is no longer active.
        if (_gamesById.TryGetValue(card.Entry.Id, out var game)) SetBacklogStatus(game, status);
    }
    private void SetBacklogStatus(GameEntry game, BacklogStatus status)
    {
        if (game.SteamAppId is not uint id || !Enum.IsDefined(status)) return;
        try
        {
            var previous = _backlog.GetStatus(_accountId, id);
            _backlog.SetStatus(_accountId, id, status);
            _undo = (_accountId, id, previous);
            UpdateEligibilitySummary(); NotifySelectionChanged(); InvalidateInsights();
            SetStatus(loc => loc.GetString("Workspace_BacklogSaved"));
        }
        catch (Exception ex) { SetStatusRaw(ex.Message); }
    }
    private void UndoBacklog()
    {
        if (_undo is not { } undo || undo.Account != _accountId) return;
        try
        {
            _backlog.SetStatus(_accountId, undo.Id, undo.Previous);
            _undo = null; UpdateEligibilitySummary(); NotifySelectionChanged(); InvalidateInsights();
        }
        catch (Exception ex) { SetStatusRaw(ex.Message); }
    }
    private void RefreshHistory()
    {
        var next = _backlog.GetHistory(_accountId).Select(DescribeDraw).ToArray();
        if (History.SequenceEqual(next)) return;
        if (next.Length > 0 && next.Skip(1).SequenceEqual(History.Take(next.Length - 1)) &&
            (next.Length == History.Count + 1 || next.Length == History.Count))
        {
            if (History.Count == next.Length) History.RemoveAt(History.Count - 1);
            History.Insert(0, next[0]);
        }
        else ((SnapshotCollection<HistoryRow>)History).ReplaceWith(next);
        OnPropertyChanged(nameof(HasHistory));
        InvalidateInsights();
    }
    private HistoryRow DescribeDraw(BacklogHistory draw)
    {
        var time = _text.DateAndTime(draw.SelectedAt);
        if (!_gamesById.TryGetValue(GameIdentifier.ForSteam(draw.AppId), out var game) || game.PlayState == PlayState.Unknown)
            return new HistoryRow(draw.AppId, draw.Title, time);
        var played = WasPlayedAfter(game, draw);
        return new HistoryRow(draw.AppId, draw.Title, time, L(played ? "History_Played" : "History_Waiting"), played);
    }
    private void NotifySelectionChanged()
    {
        UpdateSuggestions();
        UpdateSelectionReasons();
        OnPropertyChanged(nameof(SelectionReason)); OnPropertyChanged(nameof(SelectedBacklogLabel));
        OnPropertyChanged(nameof(CanUndoBacklog));
        SetBacklogStatusCommand?.RaiseCanExecuteChanged(); UndoBacklogCommand?.RaiseCanExecuteChanged();
    }
    private void NotifyLibraryChanged()
    {
        foreach (var property in new[] { nameof(TotalGameCount), nameof(EligibleGameCount), nameof(InstalledGameCount),
            nameof(FamilyGameCount), nameof(MissingNameCount), nameof(HasNoMatches), nameof(HasLibrary),
            nameof(EmptyTitle), nameof(EmptyDescription), nameof(EmptyActionCommand), nameof(EmptyActionLabel), nameof(LibraryCountSummary),
            nameof(AdvancedFilterCount), nameof(HasAdvancedFilterCount) }) OnPropertyChanged(property);
        RaiseExportCanExecuteChanged();
    }
    private void NotifyWorkspaceLocalization()
    {
        foreach (var property in new[] { nameof(PageTitle), nameof(PageSubtitle), nameof(AccountSummary), nameof(SyncSummary), nameof(SyncError), nameof(LastSyncSummary), nameof(Shortcuts) }) OnPropertyChanged(property);
        RebuildWorkspaceChoices(); RefreshDuel(accountChanged: false); InvalidateInsights();
        NotifySelectionChanged(); NotifyLibraryChanged();
    }
    private sealed class CardContent(MainViewModel owner) : ICardContent
    {
        // Only realized controls ask for a path; filtering never probes every game's filesystem.
        public string? Cover(GameEntry game) => owner._artLocator.FindHeroImage(game);
        public string Origin(GameEntry game) => owner.ReasonFor(game);
        public string Highlight(GameEntry game, BacklogStatus status)
        {
            var now = owner.Now;
            var candidate = new DrawCandidate(game, status == BacklogStatus.WantToPlay, status == BacklogStatus.Playing);
            return DrawPlanner.Explain(candidate, now) is [var strongest, ..] ? owner._text.Reason(strongest, game, now) : Origin(game);
        }
        public string Activity(GameEntry game) => owner._text.Activity(game, owner.Now);
        public string Description(GameEntry game) => owner._text.Description(game);
        // A row without a status invites to pick one instead of repeating "unsorted" down the whole list.
        public string StatusLabel(BacklogStatus status) => status == BacklogStatus.None ? owner.L("Library_Classify") : owner.StatusLabel(status);
        public string StatusActionName(GameEntry game) => owner._localizationService.GetString("Library_StatusAutomation", game.Title);
    }
    private void Dispatch(Action action)
    {
        if (_vmDisposed) return;
        if (_uiContext is null || SynchronizationContext.Current == _uiContext) action();
        else _uiContext.Post(_ => { if (!_vmDisposed) action(); }, null);
    }
    private void OnSnapshotChanged(object? sender, LibrarySnapshotEventArgs e) => Dispatch(() =>
    {
        var status = _synchronization?.Status;
        if (status?.Generation == e.Generation && status.AccountId == e.AccountId) AcceptSnapshot(e.Games, e.AccountId);
    });
    private void OnSyncStatusChanged(object? sender, EventArgs e) => Dispatch(() =>
    {
        foreach (var property in new[] { nameof(IsConnected), nameof(IsSyncBusy), nameof(IsExportWaiting), nameof(QrChallengeUrl), nameof(HasQrChallenge),
            nameof(SyncSummary), nameof(SyncError), nameof(LastSyncSummary), nameof(NetworkEnabled) }) OnPropertyChanged(property);
        ConnectSteamCommand.RaiseCanExecuteChanged(); DisconnectSteamCommand.RaiseCanExecuteChanged();
        RaiseExportCanExecuteChanged();
    });
    private async Task ConnectSteamAsync()
    {
        if (_vmDisposed || _synchronization is null) return;
        _loginCancellation?.Dispose();
        _loginCancellation = CancellationTokenSource.CreateLinkedTokenSource(_lifetime.Token);
        IsConnecting = true;
        try { await _synchronization.ConnectAsync(_loginCancellation.Token); await RefreshLibraryAsync(); }
        catch (OperationCanceledException) { SetStatus(loc => loc.GetString("Workspace_Canceled")); }
        catch (SteamLoginException) { /* The status of the synchronization already tells why. */ }
        catch (Exception ex) { SetStatusRaw(ex.Message); }
        finally { IsConnecting = false; OnSyncStatusChanged(this, EventArgs.Empty); }
    }
    private async Task DisconnectSteamAsync()
    {
        if (_vmDisposed || _synchronization is null) return;
        try { await _synchronization.DisconnectAsync(_lifetime.Token); await RefreshLibraryAsync(); }
        catch (OperationCanceledException) { }
        catch (Exception ex) { SetStatusRaw(ex.Message); }
        finally { OnSyncStatusChanged(this, EventArgs.Empty); }
    }
    public void Dispose()
    {
        if (_vmDisposed) return;
        _vmDisposed = true;
        _lifetime.Cancel(); _loginCancellation?.Cancel();
        _synchronization?.CancelSynchronization();
        _localizationService.LanguageChanged -= OnLanguageChanged;
        Preferences.PreferencesChanged -= OnPreferencesChanged;
        Preferences.Dispose();
        _cardCache.Clear();
        if (_synchronization is not null)
        {
            _synchronization.SnapshotChanged -= OnSnapshotChanged;
            _synchronization.StatusChanged -= OnSyncStatusChanged;
        }
        _loginCancellation?.Dispose(); _lifetime.Dispose();
    }
}
