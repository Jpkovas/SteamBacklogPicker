using Domain;
using Domain.Duel;
using Domain.Selection;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel
{
    private readonly Stack<DuelBracket> _duelHistory = new();
    private DuelBracket? _duel;

    public RelayCommand StartDuelCommand { get; private set; } = null!;

    /// <summary>Accepts "left" or "right".</summary>
    public RelayCommand ChooseDuelCommand { get; private set; } = null!;

    public RelayCommand UndoDuelCommand { get; private set; } = null!;

    public RelayCommand QuitDuelCommand { get; private set; } = null!;

    public bool IsDuelIdle => _duel is null;

    public bool IsDuelRunning => _duel is { IsFinished: false };

    public bool IsDuelFinished => _duel is { IsFinished: true };

    public bool CanStartDuel => DuelBracket.SizeFor(DrawableGameCount) > 0;

    public LibraryCardViewModel? DuelLeft { get; private set; }

    public LibraryCardViewModel? DuelRight { get; private set; }

    public LibraryCardViewModel? DuelChampion { get; private set; }

    public string DuelLeftAutomation => DuelLeft is { } card ? _localizationService.GetString("Duel_PickAutomation", card.Title) : string.Empty;

    public string DuelRightAutomation => DuelRight is { } card ? _localizationService.GetString("Duel_PickAutomation", card.Title) : string.Empty;

    public string DuelIntro => CanStartDuel
        ? _localizationService.GetString("Duel_IntroHelp",
            _localizationService.FormatGameCount(DuelBracket.SizeFor(DrawableGameCount)), _localizationService.FormatGameCount(DrawableGameCount))
        : L("Duel_NotEnough");

    public string DuelProgress => _duel is { IsFinished: false } duel
        ? _localizationService.GetString("Duel_Progress", L("Duel_Round_" + duel.ContendersInRound), duel.Match, duel.MatchesInRound)
        : string.Empty;

    /// <summary>Decided matches, from 0 to 1.</summary>
    public double DuelCompletion => _duel is { } duel ? (double)duel.DecidedMatches / duel.TotalMatches : 0;

    public string DuelChampionHelp => _duel is { IsFinished: true } duel
        ? _localizationService.GetString("Duel_ChampionHelp", _localizationService.FormatGameCount(duel.Size))
        : string.Empty;

    private void InitializeDuel()
    {
        StartDuelCommand = new RelayCommand(StartDuel, () => CanStartDuel);
        ChooseDuelCommand = new RelayCommand(value =>
        {
            if (value is "left") ChooseContender(DuelSide.Left);
            else if (value is "right") ChooseContender(DuelSide.Right);
        }, _ => IsDuelRunning);
        UndoDuelCommand = new RelayCommand(
            () => { if (_duelHistory.TryPop(out var previous)) ShowDuel(previous); },
            () => IsDuelRunning && _duelHistory.Count > 0);
        QuitDuelCommand = new RelayCommand(EndDuel, () => _duel is not null);
    }

    private void StartDuel()
    {
        var now = Now;
        var candidates = FindDrawCandidates(_eligibleGames, now);
        var size = DuelBracket.SizeFor(candidates.Length);
        if (size == 0) return;
        var mode = Preferences.DrawMode;
        var contenders = WeightedSampler.Sample(candidates, candidate => DrawPlanner.Weight(mode, candidate, now), size, Random.Shared);
        _duelHistory.Clear();
        ShowDuel(DuelBracket.Create(contenders.Select(candidate => candidate.Game)));
    }

    private void ChooseContender(DuelSide side)
    {
        if (_duel is not { IsFinished: false } duel) return;
        _duelHistory.Push(duel);
        var next = duel.Choose(side);
        ShowDuel(next);
        if (next.Champion is { } champion) CrownChampion(CurrentDataOf(champion));
    }

    private void CrownChampion(GameEntry champion)
    {
        _duelHistory.Clear();
        _drawnCycle.Add(champion.Id);
        _lastDraw = null;
        PreviewSelection(champion);
        SetStatus(loc => loc.GetString("Status_DuelWon", champion.Title));
        try
        {
            _selectionEngine.RecordSelection(champion);
            _backlog.RecordDraw(_accountId, champion);
            RefreshHistory();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // The player already has a winner. Only the history lost it.
            SetStatusRaw(ex.Message);
        }
    }

    private void EndDuel()
    {
        _duelHistory.Clear();
        ShowDuel(null);
    }

    /// <summary>Keeps the bracket through library updates, unless a contender is gone or belongs to someone else.</summary>
    private void RefreshDuel(bool accountChanged)
    {
        if (_duel is not { } duel) return;
        var contenderIsGone = duel.Contenders.Any(game => !_gamesById.ContainsKey(game.Id));
        // The buttons of the result act on the selected game, so the result is only valid while they are the same.
        var championIsNotSelected = duel.Champion is { } champion && champion.Id != _selectedGameEntry?.Id;
        if (accountChanged || contenderIsGone || championIsNotSelected) EndDuel();
        else ShowDuel(duel);
    }

    private void ShowDuel(DuelBracket? duel)
    {
        _duel = duel;
        DuelLeft = DuelCardFor(duel?.Left);
        DuelRight = DuelCardFor(duel?.Right);
        DuelChampion = DuelCardFor(duel?.Champion);
        foreach (var property in new[] { nameof(IsDuelIdle), nameof(IsDuelRunning), nameof(IsDuelFinished), nameof(DuelLeft), nameof(DuelRight),
            nameof(DuelChampion), nameof(DuelLeftAutomation), nameof(DuelRightAutomation), nameof(DuelProgress), nameof(DuelCompletion), nameof(DuelChampionHelp) })
            OnPropertyChanged(property);
        ChooseDuelCommand.RaiseCanExecuteChanged();
        UndoDuelCommand.RaiseCanExecuteChanged();
        QuitDuelCommand.RaiseCanExecuteChanged();
    }

    private LibraryCardViewModel? DuelCardFor(GameEntry? game) => game is null ? null : CardFor(CurrentDataOf(game));

    /// <summary>The bracket keeps the games it was created with, and the library can change in the meantime.</summary>
    private GameEntry CurrentDataOf(GameEntry game) => _gamesById.GetValueOrDefault(game.Id, game);

    private void NotifyDuelPoolChanged()
    {
        OnPropertyChanged(nameof(CanStartDuel));
        OnPropertyChanged(nameof(DuelIntro));
        StartDuelCommand?.RaiseCanExecuteChanged();
    }
}
