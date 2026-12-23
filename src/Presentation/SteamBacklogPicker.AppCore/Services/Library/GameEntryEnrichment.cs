using System;
using Domain;
using SteamClientAdapter;

namespace SteamBacklogPicker.UI.Services.Library;

internal static class GameEntryEnrichment
{
    /// <summary>Applies what the store says about the app. Missing store data never erases what is already known.</summary>
    public static GameEntry WithStoreData(this GameEntry game, SteamAppDefinition app) => game with
    {
        StoreCategoryIds = app.StoreCategoryIds.Count > 0 ? app.StoreCategoryIds : game.StoreCategoryIds,
        DeckCompatibility = app.DeckCompatibility != SteamDeckCompatibility.Unknown ? app.DeckCompatibility : game.DeckCompatibility,
        SupportedPlatforms = app.SupportedPlatforms.Count > 0 ? app.SupportedPlatforms : game.SupportedPlatforms,
        Metadata = app.Metadata == GameMetadata.Empty ? game.Metadata : app.Metadata
    };

    /// <summary>Applies the activity of the local profile. The manifest may know a session that the profile has not written yet.</summary>
    public static GameEntry WithActivity(this GameEntry game, SteamAppDefinition app) => game with
    {
        Playtime = app.Playtime ?? game.Playtime,
        RecentPlaytime = app.RecentPlaytime ?? game.RecentPlaytime,
        LastPlayed = Latest(game.LastPlayed, app.LastPlayed),
        Achievements = app.Achievements ?? game.Achievements
    };

    public static DateTimeOffset? Latest(DateTimeOffset? left, DateTimeOffset? right) => left is null || right > left ? right : left;

    public static TimeSpan? Longest(TimeSpan? left, TimeSpan? right) => left is null || right > left ? right : left;
}
