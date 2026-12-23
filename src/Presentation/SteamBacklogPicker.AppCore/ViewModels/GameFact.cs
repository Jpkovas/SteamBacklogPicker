namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>A labeled detail about a game, such as "Playtime: 12 h".</summary>
public sealed record GameFact(string Label, string Value)
{
    public override string ToString() => $"{Label}: {Value}";
}
