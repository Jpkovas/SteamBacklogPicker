namespace Domain;

public enum ControllerSupport
{
    Unknown = 0,
    Partial = 1,
    Full = 2,
}

/// <summary>
/// Store facts that Steam already keeps on disk. A missing value means "not informed", never zero.
/// </summary>
public sealed record class GameMetadata
{
    private readonly IReadOnlyList<int> _genreIds = Array.Empty<int>();
    private readonly IReadOnlyList<int> _storeTagIds = Array.Empty<int>();
    private readonly IReadOnlyList<string> _languages = Array.Empty<string>();

    public static GameMetadata Empty { get; } = new();

    /// <summary>Steam genre identifiers, in store order.</summary>
    public IReadOnlyList<int> GenreIds
    {
        get => _genreIds;
        init => _genreIds = value ?? Array.Empty<int>();
    }

    /// <summary>Steam community tag identifiers, most relevant first.</summary>
    public IReadOnlyList<int> StoreTagIds
    {
        get => _storeTagIds;
        init => _storeTagIds = value ?? Array.Empty<int>();
    }

    /// <summary>Share of positive user reviews, from 0 to 100.</summary>
    public int? ReviewPercentage { get; init; }

    /// <summary>
    /// Steam's own scale from 1 (overwhelmingly negative) to 9 (overwhelmingly positive).
    /// Unlike the percentage, it already accounts for how many reviews exist.
    /// </summary>
    public int? ReviewScore { get; init; }

    public int? MetacriticScore { get; init; }

    public DateTimeOffset? ReleaseDate { get; init; }

    /// <summary>Steam language codes, such as "english" or "brazilian".</summary>
    public IReadOnlyList<string> Languages
    {
        get => _languages;
        init => _languages = value ?? Array.Empty<string>();
    }

    public ControllerSupport ControllerSupport { get; init; }

    public string? Developer { get; init; }

    // Snapshots are compared entry by entry; reference equality on the lists would repaint the library on every refresh.
    public bool Equals(GameMetadata? other)
        => other is not null
            && (ReferenceEquals(this, other)
                || (ReviewPercentage == other.ReviewPercentage
                    && ReviewScore == other.ReviewScore
                    && MetacriticScore == other.MetacriticScore
                    && ReleaseDate == other.ReleaseDate
                    && ControllerSupport == other.ControllerSupport
                    && string.Equals(Developer, other.Developer, StringComparison.Ordinal)
                    && GenreIds.SequenceEqual(other.GenreIds)
                    && StoreTagIds.SequenceEqual(other.StoreTagIds)
                    && Languages.SequenceEqual(other.Languages, StringComparer.Ordinal)));

    public override int GetHashCode()
    {
        var hash = new HashCode();
        hash.Add(ReviewPercentage);
        hash.Add(ReviewScore);
        hash.Add(MetacriticScore);
        hash.Add(ReleaseDate);
        hash.Add(ControllerSupport);
        hash.Add(Developer, StringComparer.Ordinal);
        foreach (var genre in GenreIds) hash.Add(genre);
        foreach (var tag in StoreTagIds) hash.Add(tag);
        hash.Add(Languages.Count);
        return hash.ToHashCode();
    }
}
