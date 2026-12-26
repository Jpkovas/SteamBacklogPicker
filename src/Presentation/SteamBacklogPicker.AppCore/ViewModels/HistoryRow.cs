namespace SteamBacklogPicker.UI.ViewModels;

/// <param name="Outcome">What happened after the draw. Empty when Steam has no activity for the game.</param>
public sealed record HistoryRow(uint AppId, string Title, string Time, string Outcome = "", bool WasPlayed = false)
{
    public bool HasOutcome => Outcome.Length > 0;

    public override string ToString() => Title;
}
