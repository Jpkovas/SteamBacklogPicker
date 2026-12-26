namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>A keyboard shortcut as shown in the settings.</summary>
public sealed record ShortcutHint(string Keys, string Description)
{
    public override string ToString() => $"{Keys}: {Description}";
}

public sealed partial class MainViewModel
{
    /// <summary>Pages in the order of the menu, which is also the order of their shortcuts.</summary>
    private static readonly string[] Pages = { "discover", "duel", "library", "insights", "history", "settings" };

    public IReadOnlyList<ShortcutHint> Shortcuts => new[]
    {
        new ShortcutHint("Ctrl + D", L("Shortcut_Draw")),
        new ShortcutHint("Ctrl + F", L("Shortcut_Search")),
        new ShortcutHint(L("Shortcut_KeysPages"), L("Shortcut_Pages")),
        new ShortcutHint("F5", L("Shortcut_Sync")),
        new ShortcutHint("Enter", L("Shortcut_OpenRow")),
        new ShortcutHint("Shift + F10", L("Shortcut_ClassifyRow")),
        new ShortcutHint("\u2190  \u2192", L("Shortcut_DuelPick")),
        new ShortcutHint("Backspace", L("Shortcut_DuelUndo")),
        new ShortcutHint("Esc", L("Shortcut_Dismiss")),
    };

    /// <summary>
    /// Runs a shortcut and tells whether the key was used. Shells pass the name of the key, which WPF and
    /// Avalonia spell the same way, and only handle what depends on focus.
    /// </summary>
    public bool RunShortcut(string key, bool control)
    {
        ArgumentNullException.ThrowIfNull(key);
        if (control) return RunControlShortcut(key);
        switch (key)
        {
            case "F5":
                Run(RefreshCommand);
                return true;
            case "Escape":
                AdvancedFilters = false;
                if (IsSyncBusy) CancelSyncCommand.Execute(null);
                return true;
            case "Left" or "Right" when IsDuelPage && IsDuelRunning:
                ChooseDuelCommand.Execute(key == "Left" ? "left" : "right");
                return true;
            case "Back" when IsDuelPage:
                Run(UndoDuelCommand);
                return true;
            default:
                return false;
        }
    }

    private bool RunControlShortcut(string key)
    {
        // The number row and the numeric keypad name the same digit differently: D1 and NumPad1.
        var digit = key.StartsWith("NumPad", StringComparison.Ordinal) ? key["NumPad".Length..] : key.StartsWith('D') ? key[1..] : string.Empty;
        if (digit.Length == 1 && digit[0] - '1' is >= 0 and var index && index < Pages.Length)
        {
            NavigateCommand.Execute(Pages[index]);
            return true;
        }

        switch (key)
        {
            case "D":
                NavigateCommand.Execute("discover");
                Run(DrawCommand);
                return true;
            case "Z" when IsDuelPage:
                Run(UndoDuelCommand);
                return true;
            default:
                return false;
        }
    }

    private static void Run(System.Windows.Input.ICommand command)
    {
        if (command.CanExecute(null)) command.Execute(null);
    }
}
