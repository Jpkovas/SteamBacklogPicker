using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace SteamBacklogPicker.UI.Views;

public partial class DuelPage : UserControl
{
    public DuelPage()
    {
        InitializeComponent();
        // The button that was just pressed disappears with its panel and would take the keyboard focus along.
        FocusWhenShown(RunningState, LeftCard);
        FocusWhenShown(FinishedState, ChampionDetailsButton);
    }

    private static void FocusWhenShown(UIElement panel, UIElement target) => panel.IsVisibleChanged += (_, e) =>
    {
        if ((bool)e.NewValue) target.Dispatcher.InvokeAsync(() => target.Focus(), DispatcherPriority.Input);
    };
}
