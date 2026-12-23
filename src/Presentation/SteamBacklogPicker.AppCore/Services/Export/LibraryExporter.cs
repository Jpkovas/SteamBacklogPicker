using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Domain;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.Services.Export;

/// <summary>
/// Serializes the full known library (owned, family-shared, installed or not) in a stable,
/// machine-friendly shape. Column and property names are part of the export contract, so new ones
/// only go at the end. Genre and tag names are always in English, whatever the interface language.
/// </summary>
public static class LibraryExporter
{
    public const int SchemaVersion = 2;

    public static readonly IReadOnlyList<string> CsvColumns = new[]
    {
        "steam_app_id", "store", "store_id", "title", "ownership", "install_state", "category",
        "backlog_status", "size_on_disk_bytes", "last_played_utc", "deck_compatibility",
        "platforms", "collections", "store_category_ids",
        "playtime_minutes", "playtime_two_weeks_minutes", "achievements_unlocked", "achievements_total",
        "genres", "tags", "review_percentage", "metacritic_score", "release_date", "developer",
        "controller_support", "languages",
    };

    private const string NameLanguage = "en";

    private static readonly UTF8Encoding Utf8NoBom = new(encoderShouldEmitUTF8Identifier: false);

    public static string SuggestFileName(LibraryExportFormat format, DateTimeOffset now)
        => $"steam-library-{now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture)}.{format.FileExtension()}";

    public static Task WriteAsync(
        Stream destination,
        LibraryExportFormat format,
        IReadOnlyList<GameEntry> games,
        Func<GameEntry, BacklogStatus> backlogStatus,
        string accountId,
        DateTimeOffset exportedAt,
        CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(destination);
        ArgumentNullException.ThrowIfNull(games);
        ArgumentNullException.ThrowIfNull(backlogStatus);
        return format == LibraryExportFormat.Json
            ? WriteJsonAsync(destination, games, backlogStatus, accountId, exportedAt, cancellationToken)
            : WriteCsvAsync(destination, games, backlogStatus, cancellationToken);
    }

    private static async Task WriteCsvAsync(Stream destination, IReadOnlyList<GameEntry> games,
        Func<GameEntry, BacklogStatus> backlogStatus, CancellationToken cancellationToken)
    {
        await using var writer = new StreamWriter(destination, Utf8NoBom, 81920, leaveOpen: true) { NewLine = "\r\n" };
        await writer.WriteLineAsync(string.Join(',', CsvColumns)).ConfigureAwait(false);
        foreach (var game in games)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var metadata = game.Metadata;
            var fields = new[]
            {
                game.SteamAppId?.ToString(CultureInfo.InvariantCulture) ?? "",
                game.Id.Storefront.ToString(),
                game.Id.StoreSpecificId,
                game.Title,
                game.OwnershipType.ToString(),
                InstallStateName(game.InstallState),
                game.ProductCategory.ToString(),
                backlogStatus(game).ToString(),
                game.SizeOnDisk?.ToString(CultureInfo.InvariantCulture) ?? "",
                game.LastPlayed?.UtcDateTime.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture) ?? "",
                game.DeckCompatibility.ToString(),
                string.Join('|', Platforms(game)),
                string.Join('|', Collections(game)),
                string.Join('|', (game.StoreCategoryIds ?? Array.Empty<int>()).Select(id => id.ToString(CultureInfo.InvariantCulture))),
                Text(Minutes(game.Playtime)),
                Text(Minutes(game.RecentPlaytime)),
                Text(game.Achievements?.Unlocked),
                Text(game.Achievements?.Total),
                string.Join('|', Genres(game)),
                string.Join('|', StoreTags(game)),
                Text(metadata.ReviewPercentage),
                Text(metadata.MetacriticScore),
                ReleaseDate(game) ?? "",
                metadata.Developer ?? "",
                metadata.ControllerSupport.ToString(),
                string.Join('|', metadata.Languages),
            };
            await writer.WriteLineAsync(string.Join(',', fields.Select(EscapeCsv))).ConfigureAwait(false);
        }

        await writer.FlushAsync().ConfigureAwait(false);
    }

    private static async Task WriteJsonAsync(Stream destination, IReadOnlyList<GameEntry> games,
        Func<GameEntry, BacklogStatus> backlogStatus, string accountId, DateTimeOffset exportedAt, CancellationToken cancellationToken)
    {
        await using var json = new Utf8JsonWriter(destination, new JsonWriterOptions { Indented = true });
        json.WriteStartObject();
        json.WriteNumber("schemaVersion", SchemaVersion);
        json.WriteString("exportedAt", exportedAt.ToUniversalTime());
        json.WriteString("account", string.IsNullOrWhiteSpace(accountId) ? "local" : accountId);
        json.WriteNumber("gameCount", games.Count);
        json.WriteNumber("ownedCount", games.Count(game => game.OwnershipType == OwnershipType.Owned));
        json.WriteNumber("familySharedCount", games.Count(game => game.OwnershipType == OwnershipType.FamilyShared));
        json.WriteNumber("installedCount", games.Count(game => game.InstallState == InstallState.Installed));
        json.WriteStartArray("games");
        foreach (var game in games)
        {
            cancellationToken.ThrowIfCancellationRequested();
            json.WriteStartObject();
            if (game.SteamAppId is uint appId) json.WriteNumber("steamAppId", appId);
            else json.WriteNull("steamAppId");
            json.WriteString("store", game.Id.Storefront.ToString());
            json.WriteString("storeId", game.Id.StoreSpecificId);
            json.WriteString("title", game.Title);
            json.WriteString("ownership", game.OwnershipType.ToString());
            json.WriteString("installState", InstallStateName(game.InstallState));
            json.WriteString("category", game.ProductCategory.ToString());
            json.WriteString("backlogStatus", backlogStatus(game).ToString());
            if (game.SizeOnDisk is long size) json.WriteNumber("sizeOnDiskBytes", size);
            else json.WriteNull("sizeOnDiskBytes");
            if (game.LastPlayed is DateTimeOffset lastPlayed) json.WriteString("lastPlayedUtc", lastPlayed.ToUniversalTime());
            else json.WriteNull("lastPlayedUtc");
            json.WriteString("deckCompatibility", game.DeckCompatibility.ToString());
            WriteStringArray(json, "platforms", Platforms(game));
            WriteStringArray(json, "collections", Collections(game));
            json.WriteStartArray("storeCategoryIds");
            foreach (var id in game.StoreCategoryIds ?? Array.Empty<int>()) json.WriteNumberValue(id);
            json.WriteEndArray();
            var metadata = game.Metadata;
            WriteNumber(json, "playtimeMinutes", Minutes(game.Playtime));
            WriteNumber(json, "playtimeTwoWeeksMinutes", Minutes(game.RecentPlaytime));
            WriteNumber(json, "achievementsUnlocked", game.Achievements?.Unlocked);
            WriteNumber(json, "achievementsTotal", game.Achievements?.Total);
            WriteStringArray(json, "genres", Genres(game));
            WriteStringArray(json, "tags", StoreTags(game));
            WriteNumber(json, "reviewPercentage", metadata.ReviewPercentage);
            WriteNumber(json, "metacriticScore", metadata.MetacriticScore);
            json.WriteString("releaseDate", ReleaseDate(game));
            json.WriteString("developer", metadata.Developer);
            json.WriteString("controllerSupport", metadata.ControllerSupport.ToString());
            WriteStringArray(json, "languages", metadata.Languages);
            json.WriteEndObject();
        }

        json.WriteEndArray();
        json.WriteEndObject();
        await json.FlushAsync(cancellationToken).ConfigureAwait(false);
    }

    private static void WriteStringArray(Utf8JsonWriter json, string name, IEnumerable<string> values)
    {
        json.WriteStartArray(name);
        foreach (var value in values) json.WriteStringValue(value);
        json.WriteEndArray();
    }

    private static void WriteNumber(Utf8JsonWriter json, string name, int? value)
    {
        if (value is { } number) json.WriteNumber(name, number);
        else json.WriteNull(name);
    }

    private static string Text(int? value) => value?.ToString(CultureInfo.InvariantCulture) ?? "";

    private static int? Minutes(TimeSpan? playtime) => playtime is { } value ? (int)value.TotalMinutes : null;

    private static string? ReleaseDate(GameEntry game)
        => game.Metadata.ReleaseDate?.UtcDateTime.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    // An identifier newer than this version still says more than a missing value.
    private static IEnumerable<string> Genres(GameEntry game)
        => game.Metadata.GenreIds.Select(id => StoreVocabulary.Default.GenreName(id, NameLanguage) ?? Text(id));

    private static IEnumerable<string> StoreTags(GameEntry game)
        => game.Metadata.StoreTagIds.Select(id => StoreVocabulary.Default.TagName(id, NameLanguage) ?? Text(id));

    private static IEnumerable<string> Platforms(GameEntry game)
        => (game.SupportedPlatforms ?? Array.Empty<SteamPlatform>()).Select(platform => platform.ToString());

    private static IEnumerable<string> Collections(GameEntry game)
        => (game.Tags ?? Array.Empty<string>()).Where(tag => !string.IsNullOrWhiteSpace(tag));

#pragma warning disable CS0618 // Legacy "Shared" is normalized so consumers only see current install states.
    private static string InstallStateName(InstallState state)
        => state == InstallState.Shared ? InstallState.Available.ToString() : state.ToString();
#pragma warning restore CS0618

    private static string EscapeCsv(string value)
    {
        if (value.IndexOfAny(new[] { ',', '"', '\r', '\n' }) < 0) return value;
        return "\"" + value.Replace("\"", "\"\"", StringComparison.Ordinal) + "\"";
    }
}
