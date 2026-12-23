namespace Domain.Selection;

public static class WeightedSampler
{
    /// <summary>
    /// Picks up to <paramref name="count"/> distinct items, favoring heavier ones.
    /// Items without a positive, finite weight never enter the sample.
    /// </summary>
    public static IReadOnlyList<T> Sample<T>(IEnumerable<T> items, Func<T, double> weight, int count, Random random)
    {
        ArgumentNullException.ThrowIfNull(items);
        ArgumentNullException.ThrowIfNull(weight);
        ArgumentNullException.ThrowIfNull(random);
        if (count <= 0) return Array.Empty<T>();

        // Efraimidis-Spirakis: the largest u^(1/w) keys are a weighted sample without replacement.
        // Comparing logarithms keeps tiny weights from collapsing to the same key.
        return items
            .Select(item => (Item: item, Weight: weight(item)))
            .Where(entry => double.IsFinite(entry.Weight) && entry.Weight > 0)
            .Select(entry => (entry.Item, Key: Math.Log(1d - random.NextDouble()) / entry.Weight))
            .OrderByDescending(entry => entry.Key)
            .Take(count)
            .Select(entry => entry.Item)
            .ToArray();
    }
}
