using System.Globalization;
using ValveFormatParser;

namespace SteamClientAdapter;

/// <summary>Tolerant lookups over Valve documents, whose key casing changes between client versions.</summary>
internal static class ValveNodeReader
{
    public static ValveKeyValueNode? FindChildCaseInsensitive(ValveKeyValueNode parent, string name)
    {
        if (parent.TryGetChild(name, out var exact)) return exact;
        foreach (var (key, child) in parent.Children)
        {
            if (string.Equals(key, name, StringComparison.OrdinalIgnoreCase))
            {
                return child;
            }
        }

        return null;
    }

    public static IReadOnlyList<ValveKeyValueNode> FindNodes(ValveKeyValueNode parent, string name)
    {
        var matches = new List<ValveKeyValueNode>();

        void Visit(ValveKeyValueNode current)
        {
            if (string.Equals(current.Name, name, StringComparison.OrdinalIgnoreCase))
            {
                matches.Add(current);
            }

            foreach (var child in current.Children.Values)
            {
                Visit(child);
            }
        }

        Visit(parent);
        return matches;
    }

    public static ValveKeyValueNode? FindLargestNumericChildrenNode(IEnumerable<ValveKeyValueNode> nodes)
    {
        ValveKeyValueNode? best = null;
        var bestCount = -1;
        foreach (var node in nodes)
        {
            var numericChildren = node.Children.Keys.Count(static key =>
                uint.TryParse(key, NumberStyles.Integer, CultureInfo.InvariantCulture, out _));
            if (numericChildren > bestCount)
            {
                best = node;
                bestCount = numericChildren;
            }
        }

        return best;
    }

    public static string? ReadText(ValveKeyValueNode parent, string name)
    {
        var value = FindChildCaseInsensitive(parent, name)?.Value;
        return string.IsNullOrWhiteSpace(value) ? null : value;
    }

    public static long? ReadInteger(ValveKeyValueNode parent, string name)
        => long.TryParse(FindChildCaseInsensitive(parent, name)?.Value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var value)
            ? value
            : null;

    /// <summary>Unix seconds. Zero, negative and unrepresentable values mean "no date".</summary>
    public static DateTimeOffset? ToDate(long? seconds)
        => seconds is > 0 and <= 253402300799 ? DateTimeOffset.FromUnixTimeSeconds(seconds.Value) : null;
}
