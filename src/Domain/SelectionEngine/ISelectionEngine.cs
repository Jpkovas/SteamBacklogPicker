using Domain;

namespace Domain.Selection;

public interface ISelectionEngine
{
    SelectionPreferences GetPreferences();

    void UpdatePreferences(SelectionPreferences preferences);

    IReadOnlyList<SelectionHistoryEntry> GetHistory();

    void ClearHistory();

    GameEntry PickNext(IEnumerable<GameEntry> games);

    /// <summary>Draws with custom odds. A null function, or one that rejects every game, means equal chances.</summary>
    GameEntry PickNext(IEnumerable<GameEntry> games, Func<GameEntry, double>? weight) => PickNext(games);

    /// <summary>Records a game the player chose without a random draw, such as the winner of a duel.</summary>
    void RecordSelection(GameEntry game) => PickNext(new[] { game });

    IReadOnlyList<GameEntry> FilterGames(IEnumerable<GameEntry> games);
}
