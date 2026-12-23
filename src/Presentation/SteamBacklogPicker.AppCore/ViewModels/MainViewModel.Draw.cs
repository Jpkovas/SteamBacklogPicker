using Domain;
using Domain.Selection;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel
{
    private const int SuggestionCount = 3;
    private const int RevealFrames = 12;
    private static readonly TimeSpan RevealPause = TimeSpan.FromMilliseconds(220);

    private IReadOnlyList<GameEntry> _eligibleGames = Array.Empty<GameEntry>();
    private IReadOnlyDictionary<uint, BacklogStatus> _statuses = new Dictionary<uint, BacklogStatus>();
    private DrawOutcome? _lastDraw;
    private bool _isRevealing;
    private string _revealTitle = string.Empty;

    /// <summary>How the last game was drawn. Odds are null when every candidate had the same chance.</summary>
    private sealed record DrawOutcome(GameIdentifier Game, int Candidates, double? Odds);

    public IReadOnlyList<DrawModeViewModel> DrawModes { get; } = Enum.GetValues<DrawMode>().Select(mode => new DrawModeViewModel(mode)).ToArray();

    public RelayCommand SelectDrawModeCommand { get; private set; } = null!;

    public string DrawModeDescription => !IsDrawModeEmpty
        ? SelectedDrawMode.Description
        : L(IsStoreDataMissing ? "Draw_ModeNeedsStoreData" : "Draw_ModeEmpty");

    /// <summary>There are games to show, but none of them fits the selected mode.</summary>
    public bool IsDrawModeEmpty => _eligibleGameCount > 0 && DrawableGameCount == 0;

    /// <summary>The selected mode reads reviews or genres, and no game of the library has any. The filters are not to blame.</summary>
    private bool IsStoreDataMissing => Preferences.DrawMode is DrawMode.Acclaimed or DrawMode.QuickSession
        && _library.TrueForAll(game => game.Metadata.Equals(GameMetadata.Empty));

    public int DrawableGameCount => SelectedDrawMode.Count;

    /// <summary>Why the selected game makes sense right now. An empty list is an honest answer.</summary>
    public IReadOnlyList<string> SelectionReasons { get; private set; } = Array.Empty<string>();

    public bool HasSelectionReasons => SelectionReasons.Count > 0;

    /// <summary>How the selected game was drawn. Empty for games the user opened directly.</summary>
    public string DrawSummary => _lastDraw is { } draw && draw.Game == _selectedGameEntry?.Id
        ? draw.Odds is { } odds
            ? _localizationService.GetString("Draw_SummaryOdds", _localizationService.FormatGameCount(draw.Candidates), _text.Odds(odds))
            : _localizationService.GetString("Draw_Summary", _localizationService.FormatGameCount(draw.Candidates))
        : string.Empty;

    public bool HasDrawSummary => DrawSummary.Length > 0;

    /// <summary>The shell sets this according to the motion settings of the system.</summary>
    public bool IsMotionAllowed { get; set; }

    /// <summary>The user's own preference for the suspense before a result.</summary>
    public bool RevealAnimation
    {
        get => _userPreferences.Current.RevealAnimation;
        set
        {
            if (value == RevealAnimation) return;
            SavePreference(preferences => preferences with { RevealAnimation = value });
            OnPropertyChanged();
        }
    }

    public bool IsRevealing { get => _isRevealing; private set => SetProperty(ref _isRevealing, value); }

    public string RevealTitle { get => _revealTitle; private set => SetProperty(ref _revealTitle, value); }

    private DrawModeViewModel SelectedDrawMode => DrawModes.First(mode => mode.Mode == Preferences.DrawMode);

    private void InitializeDrawing()
    {
        SelectDrawModeCommand = new RelayCommand(value => { if (value is DrawModeViewModel mode) Preferences.DrawMode = mode.Mode; });
        UpdateDrawModes();
    }

    private BacklogStatus StatusOf(GameEntry game)
        => game.SteamAppId is uint id ? _statuses.GetValueOrDefault(id) : BacklogStatus.None;

    private DrawCandidate CandidateFor(GameEntry game)
    {
        var status = StatusOf(game);
        return new DrawCandidate(game, status == BacklogStatus.WantToPlay, status == BacklogStatus.Playing);
    }

    /// <summary>Eligible games that also fit the selected mode.</summary>
    private DrawCandidate[] FindDrawCandidates(IEnumerable<GameEntry> eligible, DateTimeOffset now)
    {
        var mode = Preferences.DrawMode;
        return eligible.Select(CandidateFor).Where(candidate => DrawPlanner.Matches(mode, candidate, now)).ToArray();
    }

    private void UpdateDrawModes()
    {
        var now = Now;
        var candidates = _eligibleGames.Select(CandidateFor).ToArray();
        foreach (var option in DrawModes)
        {
            var count = candidates.Count(candidate => DrawPlanner.Matches(option.Mode, candidate, now));
            var label = L("Draw_Mode_" + option.Mode);
            option.Update(label, L("Draw_Mode_" + option.Mode + "_Help"), count, _text.Number(count),
                $"{label}, {_localizationService.FormatGameCount(count)}", option.Mode == Preferences.DrawMode);
        }

        foreach (var property in new[] { nameof(DrawModeDescription), nameof(IsDrawModeEmpty), nameof(DrawableGameCount) }) OnPropertyChanged(property);
        DrawCommand.RaiseCanExecuteChanged();
        NotifyDuelPoolChanged();
    }

    private async Task DrawAsync()
    {
        if (_vmDisposed) return;
        if (_library.Count == 0)
        {
            await RefreshLibraryAsync().ConfigureAwait(true);
            if (_library.Count == 0)
            {
                return;
            }
        }
        var account = _accountId;
        var version = _libraryVersion;

        try
        {
            IsDrawing = true;
            SetStatus(loc => loc.GetString("Status_Drawing"));
            await Task.Yield();
            if (_vmDisposed || account != _accountId || version != _libraryVersion) return;
            var now = Now;
            var candidates = FindDrawCandidates(_selectionEngine.FilterGames(FilterWorkspaceGames()), now);
            if (AvoidRepeats)
            {
                var unplayedCycle = candidates.Where(candidate => !_drawnCycle.Contains(candidate.Game.Id)).ToArray();
                if (unplayedCycle.Length == 0)
                {
                    // Only this pool starts over. Games drawn in other modes still count as seen.
                    _drawnCycle.ExceptWith(candidates.Select(candidate => candidate.Game.Id));
                    unplayedCycle = candidates;
                }
                candidates = unplayedCycle;
            }
            if (candidates.Length == 0) { UpdateEligibilitySummary(); return; }
            var games = Array.ConvertAll(candidates, candidate => candidate.Game);
            var weights = Preferences.DrawMode == DrawMode.Curated ? WeighCandidates(candidates, now) : null;
            // Both services persist decisions. Keep their file flushes off the dispatcher,
            // then publish only while the initiating account/snapshot is still current.
            var token = _lifetime.Token;
            var game = await Task.Run(() =>
            {
                token.ThrowIfCancellationRequested();
                var selected = _selectionEngine.PickNext(games, weights is null ? null : candidate => weights.GetValueOrDefault(candidate.Id));
                _backlog.RecordDraw(account, selected);
                return selected;
            }, token).ConfigureAwait(true);
            if (_vmDisposed || account != _accountId || version != _libraryVersion) return;
            _drawnCycle.Add(game.Id);
            await RevealAsync(games, game, token).ConfigureAwait(true);
            if (_vmDisposed || account != _accountId) return;
            RefreshHistory();
            // A sync can finish during the suspense. The result stands unless it no longer fits the filters.
            if (version != _libraryVersion)
            {
                if (_eligibleGames.FirstOrDefault(candidate => candidate.Id == game.Id) is not { } current) return;
                game = current;
            }
            _lastDraw = new DrawOutcome(game.Id, games.Length, weights?.GetValueOrDefault(game.Id) / weights?.Values.Sum());
            ApplySelection(game);
            var title = game.Title;
            SetStatus(loc => loc.GetString("Status_Drawn", title));
        }
        catch (Exception ex)
        {
            if (!_vmDisposed) SetStatusRaw(ex.Message);
        }
        finally
        {
            if (!_vmDisposed) IsDrawing = false;
        }
    }

    private static Dictionary<GameIdentifier, double> WeighCandidates(IEnumerable<DrawCandidate> candidates, DateTimeOffset now)
    {
        var weights = new Dictionary<GameIdentifier, double>();
        foreach (var candidate in candidates) weights[candidate.Game.Id] = DrawPlanner.Weight(DrawMode.Curated, candidate, now);
        return weights;
    }

    /// <summary>
    /// Runs a few titles past the user, slowing down, before the result. The game is already chosen and saved at
    /// this point, so the suspense cannot change the outcome.
    /// </summary>
    private async Task RevealAsync(IReadOnlyList<GameEntry> candidates, GameEntry winner, CancellationToken token)
    {
        if (!IsMotionAllowed || !RevealAnimation || candidates.Count < 2) return;
        try
        {
            IsRevealing = true;
            for (var frame = 0; frame < RevealFrames; frame++)
            {
                var title = candidates[Random.Shared.Next(candidates.Count)].Title;
                if (title == RevealTitle) title = candidates[Random.Shared.Next(candidates.Count)].Title;
                RevealTitle = title;
                var progress = frame / (double)(RevealFrames - 1);
                await Task.Delay(TimeSpan.FromMilliseconds(45 + (130 * progress * progress)), token).ConfigureAwait(true);
            }

            RevealTitle = winner.Title;
            await Task.Delay(RevealPause, token).ConfigureAwait(true);
        }
        finally
        {
            if (!_vmDisposed) IsRevealing = false;
        }
    }

    private void UpdateSelectionReasons()
    {
        var now = Now;
        var reasons = _selectedGameEntry is { } game
            ? DrawPlanner.Explain(CandidateFor(game), now).Select(reason => _text.Reason(reason, game, now)).ToArray()
            : Array.Empty<string>();
        if (!SelectionReasons.SequenceEqual(reasons))
        {
            SelectionReasons = reasons;
            OnPropertyChanged(nameof(SelectionReasons));
            OnPropertyChanged(nameof(HasSelectionReasons));
        }

        OnPropertyChanged(nameof(DrawSummary));
        OnPropertyChanged(nameof(HasDrawSummary));
    }
}
