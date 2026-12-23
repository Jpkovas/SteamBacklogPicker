using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using QRCoder;
using QRCoder.Exceptions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;

namespace SteamBacklogPicker.UI;

public partial class MainWindow : Window
{
    private readonly MainViewModel _viewModel;
    public MainWindow(MainViewModel viewModel)
    {
        InitializeComponent();
        _viewModel = viewModel; DataContext = viewModel;
        Loaded += OnLoaded;
        // Changing the system setting takes the user out of this window, so coming back is the moment to read it again.
        Activated += (_, _) => viewModel.IsMotionAllowed = VisualMotion.AnimationsEnabled;
        viewModel.PropertyChanged += OnViewModelChanged;
        PreviewKeyDown += OnPreviewKeyDown;
        // An open list closes with the same key and comes first, so this one waits until the list let it pass.
        KeyDown += OnEscapeKeyDown;
    }
    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        var enabled = 1;
        _ = DwmSetWindowAttribute(new WindowInteropHelper(this).Handle, 20, ref enabled, sizeof(int));
    }
    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    private async void OnLoaded(object sender, RoutedEventArgs e)
    {
        Loaded -= OnLoaded;
        try { await _viewModel.InitializeAsync(); }
        catch (Exception ex) { _viewModel.StatusMessage = ex.Message; }
    }
    private void OnViewModelChanged(object? sender, PropertyChangedEventArgs e)
    {
        switch (e.PropertyName)
        {
            case nameof(MainViewModel.QrChallengeUrl):
                LoginQrImage.Source = CreateLoginQrImage(_viewModel.QrChallengeUrl);
                break;
            case nameof(MainViewModel.StatusMessage):
                Announce(StatusText);
                break;
            case nameof(MainViewModel.DuelProgress):
                Announce(DuelPage.ProgressText);
                break;
            // In a small window the draw would otherwise happen below the fold.
            case nameof(MainViewModel.IsRevealing) when _viewModel.IsRevealing:
                ScrollTo(RevealText, margin: 90);
                break;
            case nameof(MainViewModel.IsDrawing) when !_viewModel.IsDrawing:
                ScrollTo(HeroActions);
                break;
        }
    }

    // Posted, so the control already has its place in the new layout.
    private void ScrollTo(FrameworkElement control, double margin = 0) => Dispatcher.InvokeAsync(
        () => control.BringIntoView(new Rect(0, -margin, control.ActualWidth, control.ActualHeight + 2 * margin)), DispatcherPriority.Background);

    // WPF only marks a live region. Telling screen readers that its text changed is up to the application.
    private void Announce(UIElement region) => Dispatcher.InvokeAsync(() =>
    {
        if (AutomationPeer.ListenerExists(AutomationEvents.LiveRegionChanged))
            UIElementAutomationPeer.CreatePeerForElement(region)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
    }, DispatcherPriority.Background);

    internal static BitmapSource? CreateLoginQrImage(string? url)
    {
        if (url is not { Length: > 0 and < 4096 }) return null;
        // The ephemeral challenge is rendered in memory and never written to disk or diagnostics.
        try
        {
            using var generator = new QRCodeGenerator();
            using var data = generator.CreateQrCode(url, QRCodeGenerator.ECCLevel.Q);
            using var qr = new PngByteQRCode(data);
            using var input = new MemoryStream(qr.GetGraphic(8));
            var bitmap = new BitmapImage();
            bitmap.BeginInit(); bitmap.CacheOption = BitmapCacheOption.OnLoad; bitmap.StreamSource = input; bitmap.EndInit();
            bitmap.Freeze(); return bitmap;
        }
        catch (Exception ex) when (ex is DataTooLongException or ArgumentException or IOException or NotSupportedException)
        { return null; }
    }
    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        var control = Keyboard.Modifiers == ModifierKeys.Control;
        if (e.Key == Key.F && control)
        {
            _viewModel.NavigateCommand.Execute("library"); SearchBox.Focus(); SearchBox.SelectAll(); e.Handled = true;
        }
        else if (e.Key == Key.Escape) return;
        // Holding a key would otherwise decide a whole duel at once.
        else if (e.IsRepeat && _viewModel.IsDuelPage && e.Key is Key.Left or Key.Right or Key.Back or Key.Enter or Key.Space) e.Handled = true;
        else if (control || Keyboard.Modifiers == ModifierKeys.None) e.Handled = _viewModel.RunShortcut(e.Key.ToString(), control);
    }

    private void OnEscapeKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Escape) return;
        var hadFilters = _viewModel.AdvancedFilters;
        e.Handled = _viewModel.RunShortcut("Escape", control: false);
        // The focus would otherwise vanish with the panel.
        if (hadFilters) FiltersButton.Focus();
    }

    private void OnRowKeyDown(object sender, KeyEventArgs e)
    {
        // Rows keep the focus instead of handing it to their buttons, so the arrows can walk through the list.
        if (e.Key != Key.Enter || e.OriginalSource is not ListBoxItem { DataContext: { } game }) return;
        _viewModel.SelectGameCommand.Execute(game);
        e.Handled = true;
    }

    private void OnRowContextMenuOpening(object sender, ContextMenuEventArgs e)
    {
        if (e.OriginalSource is not FrameworkElement { DataContext: LibraryCardViewModel card } source) return;
        // WPF reports a position outside of the control when the keyboard asked for the menu.
        var fromKeyboard = e.CursorLeft < 0 && e.CursorTop < 0;
        ShowStatusMenu(fromKeyboard ? FindStatusButton(source) ?? source : source, card, fromKeyboard, atPointer: !fromKeyboard);
        e.Handled = true;
    }

    private void OnCardStatusClick(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { DataContext: LibraryCardViewModel card } button) return;
        ShowStatusMenu(button, card, fromKeyboard: IsUsingKeyboard, atPointer: false);
    }

    private void ShowStatusMenu(FrameworkElement target, LibraryCardViewModel card, bool fromKeyboard, bool atPointer)
    {
        // Built on demand: a menu per row would multiply the cost of scrolling a large library.
        var menu = new ContextMenu
        {
            PlacementTarget = target,
            Placement = atPointer ? PlacementMode.MousePoint : PlacementMode.Custom,
            CustomPopupPlacementCallback = AlignToRightEdge,
        };
        foreach (var choice in _viewModel.StatusChoices)
        {
            if (choice.Value == BacklogStatus.None) menu.Items.Add(new Separator());
            var item = new MenuItem { Header = choice.Label, IsCheckable = true, IsChecked = choice.Value == card.Status };
            item.Click += (_, _) =>
            {
                var row = LibraryList.Items.IndexOf(card);
                _viewModel.SetBacklogStatus(card, choice.Value);
                FocusRow(row);
            };
            menu.Items.Add(item);
        }

        Open(menu, fromKeyboard);
    }

    private static bool IsUsingKeyboard => InputManager.Current.MostRecentInputDevice is KeyboardDevice;

    private static void Open(ContextMenu menu, bool fromKeyboard)
    {
        menu.IsOpen = true;
        // Someone at the keyboard needs a place to start from.
        if (fromKeyboard) menu.Dispatcher.InvokeAsync(() => ((MenuItem)menu.Items[0]).Focus(), DispatcherPriority.Input);
    }

    private static CustomPopupPlacement[] AlignToRightEdge(Size menu, Size target, Point offset) => new[]
    {
        new CustomPopupPlacement(new Point(target.Width - menu.Width, target.Height), PopupPrimaryAxis.Horizontal),
        new CustomPopupPlacement(new Point(target.Width - menu.Width, -menu.Height), PopupPrimaryAxis.Horizontal),
    };

    private static Button? FindStatusButton(DependencyObject element)
    {
        for (var index = 0; index < VisualTreeHelper.GetChildrenCount(element); index++)
        {
            var child = VisualTreeHelper.GetChild(element, index);
            if (child is Button { Name: "StatusButton" } button) return button;
            if (FindStatusButton(child) is { } nested) return nested;
        }

        return null;
    }

    // A new status replaces the rows, and the focused one with them. A game that left the filter gives its place to the next.
    private void FocusRow(int row) => Dispatcher.InvokeAsync(() =>
    {
        if (row < 0 || LibraryList.Items.Count == 0) return;
        row = Math.Min(row, LibraryList.Items.Count - 1);
        LibraryList.ScrollIntoView(LibraryList.Items[row]);
        LibraryList.UpdateLayout();
        (LibraryList.ItemContainerGenerator.ContainerFromIndex(row) as ListBoxItem)?.Focus();
    }, DispatcherPriority.Background);

    private void OnBacklogMenuClick(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { ContextMenu: { } menu } button) return;
        menu.PlacementTarget = button;
        menu.Placement = PlacementMode.Bottom;
        Open(menu, IsUsingKeyboard);
    }
    protected override void OnClosed(EventArgs e)
    {
        _viewModel.PropertyChanged -= OnViewModelChanged;
        _viewModel.Dispose();
        LoginQrImage.Source = null;
        base.OnClosed(e);
    }
}
