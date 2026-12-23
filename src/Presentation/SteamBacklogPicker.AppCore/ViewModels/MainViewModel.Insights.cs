using Domain;
using Domain.Insights;
using Domain.Selection;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed partial class MainViewModel
{
    private const int FollowThroughDraws = 20;

    private InsightsViewModel? _insights;
    private bool _insightsOutdated = true;

    /// <summary>Null until the page is opened for the first time.</summary>
    public InsightsViewModel? Insights { get => _insights; private set => SetProperty(ref _insights, value); }

    public bool ShowsInsights => Insights?.HasActivityData == true;

    /// <summary>Shows the games behind a bar in the library.</summary>
    public RelayCommand OpenInsightCommand { get; private set; } = null!;

    private void InitializeInsights()
    {
        OpenInsightCommand = new RelayCommand(value =>
        {
            if (value is not InsightBar bar) return;
            // The report covers every game, finished and hidden ones included, so the list has to as well.
            ReplaceFilters(new SelectionFilters
            {
                Playtime = bar.Band,
                RequiredGenreId = bar.Term.Kind == Services.Store.StoreTermKind.Genre ? bar.Term.Id : null,
            }, "all");
            ActivePage = "library";
        });
    }

    private void InvalidateInsights()
    {
        _insightsOutdated = true;
        UpdateInsights();
    }

    /// <summary>The report walks the whole library, so it is only rebuilt while someone is looking at it.</summary>
    private void UpdateInsights()
    {
        if (!IsInsightsPage || !_insightsOutdated) return;
        _insightsOutdated = false;
        var draws = _backlog.GetHistory(_accountId)
            .Select(draw => (Draw: draw, Game: _gamesById.GetValueOrDefault(GameIdentifier.ForSteam(draw.AppId))))
            .Where(entry => entry.Game is { PlayState: not PlayState.Unknown })
            .DistinctBy(entry => entry.Draw.AppId)
            .Take(FollowThroughDraws)
            .ToArray();
        Insights = new InsightsViewModel(
            BacklogAnalyzer.Analyze(_library, game => StatusOf(game) is BacklogStatus.Completed or BacklogStatus.Hidden),
            draws.Length,
            draws.Count(entry => WasPlayedAfter(entry.Game!, entry.Draw)),
            _localizationService,
            _text);
        OnPropertyChanged(nameof(ShowsInsights));
    }

    private static bool WasPlayedAfter(GameEntry game, BacklogHistory draw) => game.LastPlayed >= draw.SelectedAt;
}
