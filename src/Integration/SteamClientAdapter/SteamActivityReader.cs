using System.Globalization;
using System.Text.Json;
using Domain;
using ValveFormatParser;
using static SteamClientAdapter.ValveNodeReader;

namespace SteamClientAdapter;

/// <summary>What the local profile knows about one app. Null values mean "not recorded".</summary>
internal sealed record class AppActivity(TimeSpan? Playtime, TimeSpan? RecentPlaytime, DateTimeOffset? LastPlayed, bool PlayedAtUnknownDate)
{
    public bool WasPlayed => Playtime > TimeSpan.Zero || LastPlayed is not null || PlayedAtUnknownDate;

    public AppActivity MergeWith(AppActivity other) => new(
        Max(Playtime, other.Playtime),
        Max(RecentPlaytime, other.RecentPlaytime),
        LastPlayed is null || other.LastPlayed > LastPlayed ? other.LastPlayed : LastPlayed,
        PlayedAtUnknownDate || other.PlayedAtUnknownDate);

    private static TimeSpan? Max(TimeSpan? left, TimeSpan? right) => left is null || right > left ? right : left;
}

/// <summary>Reads playtime, sessions and achievements that Steam mirrors on disk for the current account.</summary>
internal static class SteamActivityReader
{
    // Steam writes "86400" when it knows that a game was played but not when.
    private const long UnknownDateSentinel = 86400;

    // More than any human lifetime. Anything above it is a damaged file, not dedication.
    private const long MaxMinutes = 60L * 24 * 366 * 120;

    private static readonly TimeSpan RecentWindow = TimeSpan.FromDays(14);

    /// <summary>Merges every record into <paramref name="activity"/> and returns the apps that were actually played.</summary>
    public static IReadOnlyList<uint> Collect(
        IEnumerable<ValveKeyValueNode> appsNodes,
        DateTimeOffset now,
        Dictionary<uint, AppActivity> activity)
    {
        var played = new List<uint>();
        foreach (var (key, node) in appsNodes.SelectMany(apps => apps.Children))
        {
            if (!uint.TryParse(key, NumberStyles.None, CultureInfo.InvariantCulture, out var appId) || appId == 0) continue;
            if (Read(node, now) is not { } record) continue;
            activity[appId] = activity.TryGetValue(appId, out var known) ? known.MergeWith(record) : record;
            if (record.WasPlayed) played.Add(appId);
        }

        return played;
    }

    public static IReadOnlyDictionary<uint, AchievementProgress> ReadAchievements(ReadOnlySpan<byte> json)
    {
        var progress = new Dictionary<uint, AchievementProgress>();
        var reader = new Utf8JsonReader(json, new JsonReaderOptions { MaxDepth = 64 });
        if (!reader.Read() || reader.TokenType != JsonTokenType.StartObject) return progress;
        while (reader.Read() && reader.TokenType == JsonTokenType.PropertyName)
        {
            var isMap = reader.ValueTextEquals("mapCache"u8);
            reader.Read();
            if (!isMap || reader.TokenType != JsonTokenType.StartArray)
            {
                reader.Skip();
                continue;
            }

            // Pairs are read one at a time; the whole document can take tens of megabytes.
            while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
            {
                using var pair = JsonDocument.ParseValue(ref reader);
                if (TryReadAchievements(pair.RootElement, out var appId, out var value)) progress[appId] = value;
            }
        }

        return progress;
    }

    private static AppActivity? Read(ValveKeyValueNode node, DateTimeOffset now)
    {
        var lastPlayed = ReadInteger(node, "LastPlayed");
        var playtime = ReadMinutes(node, "Playtime");
        var recent = ReadMinutes(node, "Playtime2wks");
        if (lastPlayed is null && playtime is null && recent is null) return null;

        var session = lastPlayed == UnknownDateSentinel ? null : ToDate(lastPlayed);
        // The two-week counter is only refreshed while Steam runs, so an old session outranks it.
        if (session is { } date && now - date > RecentWindow) recent = null;
        return new AppActivity(playtime, recent, session, lastPlayed == UnknownDateSentinel);
    }

    private static TimeSpan? ReadMinutes(ValveKeyValueNode node, string name)
        => ReadInteger(node, name) is >= 0 and <= MaxMinutes and var minutes ? TimeSpan.FromMinutes(minutes) : null;

    private static bool TryReadAchievements(JsonElement pair, out uint appId, out AchievementProgress progress)
    {
        appId = 0;
        progress = default!;
        if (pair.ValueKind != JsonValueKind.Array || pair.GetArrayLength() != 2 ||
            pair[0].ValueKind != JsonValueKind.Number || !pair[0].TryGetUInt32(out appId) || appId == 0 ||
            pair[1].ValueKind != JsonValueKind.Object ||
            !TryReadCount(pair[1], "total", out var total) || total == 0 ||
            !TryReadCount(pair[1], "unlocked", out var unlocked)) return false;
        progress = new AchievementProgress(Math.Min(unlocked, total), total);
        return true;
    }

    private static bool TryReadCount(JsonElement element, string name, out int value)
    {
        value = 0;
        return element.TryGetProperty(name, out var property) && property.ValueKind == JsonValueKind.Number &&
            property.TryGetInt32(out value) && value >= 0;
    }
}
