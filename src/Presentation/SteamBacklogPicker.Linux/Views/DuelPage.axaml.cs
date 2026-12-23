using Avalonia;
using Avalonia.Controls;
using Avalonia.Threading;

namespace SteamBacklogPicker.Linux.Views;

public partial class DuelPage : UserControl
{
    public DuelPage()
    {
        InitializeComponent();
        // The button that was just pressed disappears with its panel and would take the keyboard focus along.
        FocusWhenShown(RunningState, LeftCard);
        FocusWhenShown(FinishedState, ChampionDetailsButton);
    }

    private static void FocusWhenShown(Control panel, Control target) => panel.PropertyChanged += (_, e) =>
    {
        if (e.Property == IsVisibleProperty && panel.IsVisible) Dispatcher.UIThread.Post(() => target.Focus());
    };
}
