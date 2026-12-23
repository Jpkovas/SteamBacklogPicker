using Domain;

namespace SteamBacklogPicker.UI.Services.Library;

/// <summary>The kinds of app that Steam's files, store and services name, each in its own spelling.</summary>
internal static class SteamProductTypes
{
    /// <summary>Null when Steam did not tell.</summary>
    public static ProductCategory? ToCategory(string? type) => type?.Trim().ToLowerInvariant() switch
    {
        null or "" or "unknown" or "invalid" => null,
        "game" => ProductCategory.Game,
        "music" or "musicalbum" or "audio" or "soundtrack" => ProductCategory.Soundtrack,
        "application" or "software" => ProductCategory.Software,
        "tool" => ProductCategory.Tool,
        "video" or "movie" or "series" or "tv" or "episode" => ProductCategory.Video,
        "dlc" => ProductCategory.DLC,
        _ => ProductCategory.Other,
    };
}
