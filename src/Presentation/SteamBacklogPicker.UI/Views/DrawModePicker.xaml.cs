using System.Windows;
using System.Windows.Controls;
using SteamBacklogPicker.UI.ViewModels;

namespace SteamBacklogPicker.UI.Views;

public partial class DrawModePicker : UserControl
{
    public DrawModePicker() => InitializeComponent();

    // Not a command: assistive technology selects a radio button without clicking it.
    private void OnModeChecked(object sender, RoutedEventArgs e)
    {
        if (DataContext is MainViewModel viewModel && sender is RadioButton { DataContext: DrawModeViewModel { IsSelected: false } mode })
            viewModel.SelectDrawModeCommand.Execute(mode);
    }
}
