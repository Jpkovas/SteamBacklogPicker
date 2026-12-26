using Domain;

namespace SteamBacklogPicker.UI.Services.Store;

public enum StoreTermKind
{
    Any = 0,
    Genre = 1,
    Tag = 2,
}

/// <summary>A genre or a community tag. The default value accepts every game.</summary>
public readonly record struct StoreTerm(StoreTermKind Kind, int Id)
{
    public static StoreTerm Genre(int id) => new(StoreTermKind.Genre, id);

    public static StoreTerm Tag(int id) => new(StoreTermKind.Tag, id);

    /// <summary>Counts how many games carry each genre and tag.</summary>
    public static IReadOnlyDictionary<StoreTerm, int> Count(IEnumerable<GameEntry> games)
    {
        ArgumentNullException.ThrowIfNull(games);
        var counts = new Dictionary<StoreTerm, int>();
        foreach (var game in games)
        {
            foreach (var term in game.Metadata.GenreIds.Distinct().Select(Genre).Concat(game.Metadata.StoreTagIds.Distinct().Select(Tag)))
                counts[term] = counts.GetValueOrDefault(term) + 1;
        }

        return counts;
    }
}
