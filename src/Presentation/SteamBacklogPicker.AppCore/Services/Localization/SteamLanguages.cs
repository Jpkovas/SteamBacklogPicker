namespace SteamBacklogPicker.UI.Services.Localization;

public static class SteamLanguages
{
    /// <summary>Converts an interface language to the code Steam uses in its own files.</summary>
    public static string FromInterface(string language)
    {
        ArgumentNullException.ThrowIfNull(language);
        return language.ToLowerInvariant() switch
        {
            "pt" or "pt-br" or "brazilian" => "brazilian",
            "pt-pt" or "portuguese" => "portuguese",
            "es" or "es-es" or "spanish" => "spanish",
            "de" or "de-de" or "german" => "german",
            "fr" or "fr-fr" or "french" => "french",
            _ => "english",
        };
    }
}
