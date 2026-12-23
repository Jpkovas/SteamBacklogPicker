using System.Globalization;
using System.Text.Json;

namespace SteamTestUtilities.ValveFormat;

/// <summary>One app of a synthetic Steam installation. Everything left null stays out of the generated files.</summary>
public sealed record class SteamProfileApp(uint AppId, string Name)
{
    public string Type { get; init; } = "Game";
    public bool Installed { get; init; }
    public long SizeOnDisk { get; init; }
    public bool Owned { get; init; } = true;
    public bool FamilyShared { get; init; }

    /// <summary>False keeps the app only in appinfo.vdf, as happens with apps outside the profile.</summary>
    public bool InProfile { get; init; } = true;

    public int? PlaytimeMinutes { get; init; }
    public int? RecentMinutes { get; init; }
    public DateTimeOffset? LastPlayed { get; init; }
    public (int Unlocked, int Total)? Achievements { get; init; }
    public IReadOnlyList<int> Genres { get; init; } = Array.Empty<int>();
    public IReadOnlyList<int> StoreTags { get; init; } = Array.Empty<int>();
    public IReadOnlyList<int> Categories { get; init; } = Array.Empty<int>();
    public IReadOnlyList<string> Languages { get; init; } = Array.Empty<string>();
    public int? ReviewPercentage { get; init; }
    public int? ReviewScore { get; init; }
    public int? MetacriticScore { get; init; }
    public DateTimeOffset? ReleaseDate { get; init; }
    public string? ControllerSupport { get; init; }
    public string? Developer { get; init; }
    public string OsList { get; init; } = "windows,linux";
    public int? DeckCategory { get; init; }
}

/// <summary>Writes a Steam directory with the same layout and formats as the real client.</summary>
public sealed class SteamProfileBuilder
{
    public const string DefaultSteamId = "76561198000000000";
    private const ulong SteamIdOffset = 76561197960265728UL;

    private readonly string _steamDirectory;
    private readonly string _steamId;
    private readonly List<SteamProfileApp> _apps = new();
    private readonly Dictionary<string, uint[]> _collections = new(StringComparer.Ordinal);

    public SteamProfileBuilder(string steamDirectory, string steamId = DefaultSteamId)
    {
        _steamDirectory = steamDirectory;
        _steamId = steamId;
    }

    public string UserDirectory => Path.Combine(_steamDirectory, "userdata",
        (ulong.Parse(_steamId, CultureInfo.InvariantCulture) - SteamIdOffset).ToString(CultureInfo.InvariantCulture));

    public SteamProfileBuilder Add(params SteamProfileApp[] apps)
    {
        _apps.AddRange(apps);
        return this;
    }

    public SteamProfileBuilder AddCollection(string name, params uint[] appIds)
    {
        _collections[name] = appIds;
        return this;
    }

    public void Write()
    {
        WriteText(Path.Combine(_steamDirectory, "config", "loginusers.vdf"), "users",
            new ValveObject().Set(_steamId, new ValveObject().Set("AccountName", "tester").Set("PersonaName", "Tester").Set("MostRecent", "1").Set("Timestamp", "1700000000")));
        WriteText(Path.Combine(_steamDirectory, "steamapps", "libraryfolders.vdf"), "libraryfolders",
            new ValveObject().Set("0", new ValveObject().Set("path", _steamDirectory)));
        WriteText(Path.Combine(UserDirectory, "config", "localconfig.vdf"), "UserLocalConfigStore", BuildLocalConfig());
        WriteCollections();
        WriteAchievements();
        WriteManifests();

        var appInfo = Path.Combine(_steamDirectory, "appcache", "appinfo.vdf");
        Directory.CreateDirectory(Path.GetDirectoryName(appInfo)!);
        using var stream = new FileStream(appInfo, FileMode.Create, FileAccess.ReadWrite);
        ValveDocumentWriter.WriteAppInfo(stream, _apps.Select(app => new KeyValuePair<uint, ValveObject>(app.AppId, BuildAppInfo(app))));
    }

    public static ValveObject BuildAppInfo(SteamProfileApp app)
    {
        var common = new ValveObject()
            .Set("name", app.Name)
            .Set("type", app.Type)
            .Set("oslist", app.OsList)
            .Set("genres", ListOrNull(app.Genres))
            .Set("primary_genre", app.Genres.Count > 0 ? app.Genres[0] : null)
            .Set("store_tags", ListOrNull(app.StoreTags))
            .Set("review_score", app.ReviewScore)
            .Set("review_percentage", app.ReviewPercentage)
            .Set("metacritic_score", app.MetacriticScore)
            .Set("steam_release_date", (int?)app.ReleaseDate?.ToUnixTimeSeconds())
            .Set("controller_support", app.ControllerSupport);
        if (app.Categories.Count > 0)
        {
            var categories = new ValveObject();
            foreach (var category in app.Categories) categories.Set($"category_{category}", 1);
            common.Set("category", categories);
        }

        if (app.Languages.Count > 0)
        {
            var languages = new ValveObject();
            foreach (var language in app.Languages) languages.Set(language, new ValveObject().Set("supported", "true"));
            common.Set("supported_languages", languages);
        }

        if (app.Developer is not null)
        {
            common.Set("associations", ValveObject.FromList(new[]
            {
                new ValveObject().Set("type", "publisher").Set("name", app.Developer + " Publishing"),
                new ValveObject().Set("type", "developer").Set("name", app.Developer)
            }));
        }

        if (app.DeckCategory is { } deck) common.Set("steam_deck_compatibility", new ValveObject().Set("category", deck));
        return new ValveObject()
            .Set("appid", (int)app.AppId)
            .Set("common", common)
            .Set("extended", new ValveObject().Set("developer", app.Developer))
            .Set("config", new ValveObject().Set("installdir", app.Name));
    }

    private static ValveObject? ListOrNull(IReadOnlyList<int> values) => values.Count == 0 ? null : ValveObject.FromList(values);

    private ValveObject BuildLocalConfig()
    {
        var activity = new ValveObject();
        // The client keeps controller settings in a second, usually larger, "apps" node.
        var settings = new ValveObject();
        foreach (var app in _apps.Where(app => app.InProfile))
        {
            var id = app.AppId.ToString(CultureInfo.InvariantCulture);
            settings.Set(id, new ValveObject()
                .Set("UseSteamControllerConfig", "0")
                .Set("is_owned", app.Owned ? "1" : null)
                .Set("IsSubscribedFromFamilySharing", app.FamilyShared ? "1" : null));
            if (app.PlaytimeMinutes is null && app.LastPlayed is null) continue;
            activity.Set(id, new ValveObject()
                .Set("LastPlayed", app.LastPlayed?.ToUnixTimeSeconds() ?? 0)
                .Set("Playtime2wks", app.RecentMinutes)
                .Set("Playtime", app.PlaytimeMinutes));
        }

        return new ValveObject()
            .Set("Software", new ValveObject().Set("Valve", new ValveObject().Set("Steam", new ValveObject().Set("apps", activity))))
            .Set("apps", settings);
    }

    private void WriteCollections()
    {
        if (_collections.Count == 0) return;
        var entries = _collections.Select(collection => new object[]
        {
            "user-collections.uc-" + collection.Key,
            new
            {
                key = "user-collections.uc-" + collection.Key,
                timestamp = 1700000000,
                value = JsonSerializer.Serialize(new { id = "uc-" + collection.Key, name = collection.Key, added = collection.Value, removed = Array.Empty<uint>() })
            }
        });
        WriteFile(Path.Combine(UserDirectory, "config", "cloudstorage", "cloud-storage-namespace-1.json"), JsonSerializer.Serialize(entries));
    }

    private void WriteAchievements()
    {
        var entries = _apps.Where(app => app.Achievements is not null).Select(app => new object[]
        {
            app.AppId,
            new { appid = app.AppId, total = app.Achievements!.Value.Total, unlocked = app.Achievements.Value.Unlocked, cache_time = 1700000000 }
        }).ToArray();
        if (entries.Length == 0) return;
        WriteFile(Path.Combine(UserDirectory, "config", "librarycache", "achievement_progress.json"),
            JsonSerializer.Serialize(new { nVersion = 2, mapCache = entries }));
    }

    private void WriteManifests()
    {
        foreach (var app in _apps.Where(app => app.Installed))
        {
            WriteText(Path.Combine(_steamDirectory, "steamapps", $"appmanifest_{app.AppId}.acf"), "AppState", new ValveObject()
                .Set("appid", app.AppId.ToString(CultureInfo.InvariantCulture))
                .Set("name", app.Name)
                .Set("StateFlags", "4")
                .Set("installdir", app.Name)
                .Set("LastPlayed", app.LastPlayed?.ToUnixTimeSeconds() ?? 0)
                .Set("SizeOnDisk", app.SizeOnDisk)
                .Set("LastOwner", _steamId));
        }
    }

    private static void WriteText(string path, string name, ValveObject root) => WriteFile(path, ValveDocumentWriter.ToText(name, root));

    private static void WriteFile(string path, string content)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, content);
    }
}
