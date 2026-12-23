namespace Domain.Selection;

/// <summary>
/// Suggestions that rotate every day and stay put during it. The luck of each game depends only on the game
/// and the date, so settling one suggestion replaces it without shuffling the others.
/// </summary>
public static class DailyPicks
{
    // A large library is mostly neutral games. Without sharpening, their sheer number would bury the good fits.
    private const double Sharpness = 4;

    public static IReadOnlyList<DrawCandidate> Choose(IEnumerable<DrawCandidate> candidates, DateTimeOffset now, int count)
    {
        ArgumentNullException.ThrowIfNull(candidates);
        if (count <= 0) return Array.Empty<DrawCandidate>();
        var day = DateOnly.FromDateTime(now.Date).DayNumber;
        return candidates
            .Select(candidate => (Candidate: candidate, Key: Math.Log(Luck(candidate.Game.Id, day)) / Math.Pow(DrawPlanner.Affinity(candidate, now), Sharpness)))
            .OrderByDescending(entry => entry.Key)
            .ThenBy(entry => entry.Candidate.Game.Id.StoreSpecificId, StringComparer.Ordinal)
            .Take(count)
            .Select(entry => entry.Candidate)
            .ToArray();
    }

    /// <summary>A repeatable number between 0 and 1. String hash codes change on every run and cannot be used here.</summary>
    private static double Luck(GameIdentifier id, int day)
    {
        var hash = 14695981039346656037UL;
        foreach (var character in id.StoreSpecificId) hash = (hash ^ character) * 1099511628211UL;
        hash = (hash ^ (ulong)id.Storefront) * 1099511628211UL;
        hash = (hash ^ (uint)day) * 1099511628211UL;

        // Neighboring identifiers and dates differ by a few bits; this finalizer spreads them over the whole range.
        hash = (hash ^ (hash >> 30)) * 0xBF58476D1CE4E5B9UL;
        hash = (hash ^ (hash >> 27)) * 0x94D049BB133111EBUL;
        hash ^= hash >> 31;
        return ((hash >> 11) + 1) / (double)((1UL << 53) + 1);
    }
}
