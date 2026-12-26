using System.Globalization;
using Domain;
using ValveFormatParser;
using static SteamClientAdapter.ValveNodeReader;

namespace SteamClientAdapter;

/// <summary>Translates the "common" section of appinfo.vdf into store facts.</summary>
internal static class SteamStoreDataReader
{
    private const string CategoryPrefix = "category_";

    public static SteamAppDefinition Describe(uint appId, ValveKeyValueNode node)
    {
        var common = FindChildCaseInsensitive(node, "common");
        return common is null
            ? new SteamAppDefinition(appId, null, false, null, null)
            : new SteamAppDefinition(appId, ReadText(common, "name"), false, ReadText(common, "type"), null)
            {
                StoreCategoryIds = ReadStoreCategories(common),
                DeckCompatibility = ReadDeckCompatibility(common),
                SupportedPlatforms = ReadSupportedPlatforms(common),
                Metadata = ReadMetadata(common)
            };
    }

    private static GameMetadata ReadMetadata(ValveKeyValueNode common)
    {
        var reviewScore = ReadWithin(common, "review_score", 1, 9);
        var reviewPercentage = ReadWithin(common, "review_percentage", 0, 100);
        return new GameMetadata
        {
            GenreIds = ReadOrderedIds(common, "genres", ReadWithin(common, "primary_genre", 1, int.MaxValue)),
            StoreTagIds = ReadOrderedIds(common, "store_tags"),
            // Apps without reviews carry a zero. Showing "0% positive" for them would be slander.
            ReviewPercentage = reviewPercentage == 0 && reviewScore is null ? null : reviewPercentage,
            ReviewScore = reviewScore,
            MetacriticScore = ReadWithin(common, "metacritic_score", 1, 100),
            ReleaseDate = ToDate(ReadInteger(common, "original_release_date")) ?? ToDate(ReadInteger(common, "steam_release_date")),
            Languages = ReadLanguages(common),
            ControllerSupport = ReadText(common, "controller_support")?.ToLowerInvariant() switch
            {
                "full" => ControllerSupport.Full,
                "partial" => ControllerSupport.Partial,
                _ => ControllerSupport.Unknown,
            },
            Developer = ReadDeveloper(common)
        };
    }

    private static int? ReadWithin(ValveKeyValueNode common, string name, int minimum, int maximum)
        => ReadInteger(common, name) is { } value && value >= minimum && value <= maximum ? (int)value : null;

    // Steam stores lists as objects keyed by position, and the position carries the relevance.
    private static IEnumerable<ValveKeyValueNode> InOrder(ValveKeyValueNode? list)
        => list is null
            ? Enumerable.Empty<ValveKeyValueNode>()
            : list.Children
                .OrderBy(child => int.TryParse(child.Key, NumberStyles.None, CultureInfo.InvariantCulture, out var position) ? position : int.MaxValue)
                .Select(child => child.Value);

    private static IReadOnlyList<int> ReadOrderedIds(ValveKeyValueNode common, string name, int? first = null)
    {
        var ids = new List<int>();
        if (first is { } leading) ids.Add(leading);
        foreach (var node in InOrder(FindChildCaseInsensitive(common, name)))
        {
            if (int.TryParse(node.Value, NumberStyles.None, CultureInfo.InvariantCulture, out var id) && id > 0 && !ids.Contains(id)) ids.Add(id);
        }

        return ids.Count == 0 ? Array.Empty<int>() : ids.ToArray();
    }

    private static IReadOnlyList<string> ReadLanguages(ValveKeyValueNode common)
    {
        var detailed = FindChildCaseInsensitive(common, "supported_languages")?.Children
            .Where(language => FindChildCaseInsensitive(language.Value, "supported") is { } supported && supported.TryGetBoolean(out var value) && value);
        var simple = FindChildCaseInsensitive(common, "languages")?.Children
            .Where(language => language.Value.TryGetBoolean(out var value) && value);
        var languages = (detailed ?? Array.Empty<KeyValuePair<string, ValveKeyValueNode>>())
            .Concat(simple ?? Array.Empty<KeyValuePair<string, ValveKeyValueNode>>())
            .Select(language => language.Key.ToLowerInvariant())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        return languages.Length == 0 ? Array.Empty<string>() : languages;
    }

    private static string? ReadDeveloper(ValveKeyValueNode common)
        => InOrder(FindChildCaseInsensitive(common, "associations"))
            .Where(association => string.Equals(ReadText(association, "type"), "developer", StringComparison.OrdinalIgnoreCase))
            .Select(association => ReadText(association, "name")?.Trim())
            .FirstOrDefault(name => name is not null);

    private static IReadOnlyList<int> ReadStoreCategories(ValveKeyValueNode common)
    {
        var categoryNode = FindChildCaseInsensitive(common, "category");
        if (categoryNode is null)
        {
            return Array.Empty<int>();
        }

        var categories = new List<int>();
        foreach (var (key, child) in categoryNode.Children)
        {
            if (!key.StartsWith(CategoryPrefix, StringComparison.OrdinalIgnoreCase) ||
                !int.TryParse(key.AsSpan(CategoryPrefix.Length), NumberStyles.Integer, CultureInfo.InvariantCulture, out var categoryId) ||
                (child.TryGetBoolean(out var enabled) && !enabled))
            {
                continue;
            }

            categories.Add(categoryId);
        }

        if (categories.Count == 0)
        {
            return Array.Empty<int>();
        }

        categories.Sort();
        return categories;
    }

    private static SteamDeckCompatibility ReadDeckCompatibility(ValveKeyValueNode common)
    {
        var deck = FindChildCaseInsensitive(common, "steam_deck_compatibility");
        if (deck is null)
        {
            return SteamDeckCompatibility.Unknown;
        }

        return (ReadInteger(deck, "category") ?? ReadInteger(deck, "overall_category")) switch
        {
            1 => SteamDeckCompatibility.Unsupported,
            2 => SteamDeckCompatibility.Playable,
            3 => SteamDeckCompatibility.Verified,
            _ => SteamDeckCompatibility.Unknown,
        };
    }

    private static IReadOnlyList<SteamPlatform> ReadSupportedPlatforms(ValveKeyValueNode common)
    {
        var osList = ReadText(common, "oslist");
        if (osList is null)
        {
            return Array.Empty<SteamPlatform>();
        }

        var platforms = new List<SteamPlatform>();
        foreach (var item in osList.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            var platform = item.ToLowerInvariant() switch
            {
                "windows" or "win" => SteamPlatform.Windows,
                "macos" or "mac" or "osx" => SteamPlatform.MacOS,
                "linux" or "steamdeck" => SteamPlatform.Linux,
                _ => (SteamPlatform?)null,
            };

            if (platform.HasValue && !platforms.Contains(platform.Value))
            {
                platforms.Add(platform.Value);
            }
        }

        return platforms;
    }
}
