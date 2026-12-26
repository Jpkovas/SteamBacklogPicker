using Domain;
using SteamBacklogPicker.UI.Services.Localization;

namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>Lists what is known about a game, most useful first.</summary>
internal static class GameFactSheet
{
    private const int GenreLimit = 3;

    public static IReadOnlyList<GameFact> Describe(GameEntry game, ILocalizationService localization, GameTextFormatter text, DateTimeOffset now)
    {
        var facts = new List<GameFact>();
        void Add(string key, string? value)
        {
            if (!string.IsNullOrWhiteSpace(value)) facts.Add(new GameFact(localization.GetString(key), value));
        }

        if (game.PlayState == PlayState.NeverPlayed) Add("Fact_Playtime", localization.GetString("Fact_NeverOpened"));
        else if (game.Playtime is { } playtime && playtime > TimeSpan.Zero) Add("Fact_Playtime", text.Playtime(playtime));
        if (game.LastPlayed is { } lastPlayed) Add("Fact_LastSession", text.Ago(lastPlayed, now));

        var metadata = game.Metadata;
        if (metadata.ReviewPercentage is { } reviews) Add("Fact_Reviews", localization.GetString("Fact_ReviewsValue", text.Percentage(reviews)));
        if (metadata.MetacriticScore is { } metacritic) Add("Fact_Metacritic", text.Number(metacritic));
        if (game.Achievements is { Total: > 0 } achievements)
            Add("Fact_Achievements", localization.GetString("Fact_AchievementsValue", text.Number(achievements.Unlocked), text.Number(achievements.Total)));
        Add("Fact_Genres", text.Genres(game, GenreLimit));
        Add("Fact_Developer", metadata.Developer);
        if (metadata.ReleaseDate is { } release) Add("Fact_Release", text.Month(release));
        Add("Fact_Controller", metadata.ControllerSupport switch
        {
            ControllerSupport.Full => localization.GetString("Fact_ControllerFull"),
            ControllerSupport.Partial => localization.GetString("Fact_ControllerPartial"),
            _ => null,
        });
        Add("Fact_Deck", game.DeckCompatibility switch
        {
            SteamDeckCompatibility.Verified => localization.GetString("Fact_DeckVerified"),
            SteamDeckCompatibility.Playable => localization.GetString("Fact_DeckPlayable"),
            SteamDeckCompatibility.Unsupported => localization.GetString("Fact_DeckUnsupported"),
            _ => null,
        });
        if (game.InstallState == InstallState.Installed && game.SizeOnDisk is > 0 and var size) Add("Fact_Size", text.Size(size));
        return facts;
    }
}
