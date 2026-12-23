using System.ComponentModel;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Avalonia.VisualTree;
using QRCoder;
using SteamBacklogPicker.Linux.Controls;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;

namespace SteamBacklogPicker.Linux.Views;

public partial class MainWindow : Window
{
    private MainViewModel? _viewModel;
    private Bitmap? _qrBitmap;
    private string? _renderedQrChallenge;
    private readonly CancellationTokenSource _viewLifetime = new();
    private Key _pressedKey = Key.None;

    public MainWindow()
    {
        InitializeComponent();
        DataContextChanged += OnDataContextChanged;
        Opened += OnOpened;
        KeyDown += OnKeyDown;
        // Tunnelling, because focus navigation would otherwise take the arrows first.
        AddHandler(KeyDownEvent, OnPreviewKeyDown, RoutingStrategies.Tunnel);
        AddHandler(KeyUpEvent, (_, _) => _pressedKey = Key.None, RoutingStrategies.Tunnel);
        Deactivated += (_, _) => _pressedKey = Key.None;
    }

    public MainWindow(MainViewModel viewModel) : this() => DataContext = viewModel;

    private void OnDataContextChanged(object? sender, EventArgs e)
    {
        if (_viewModel is not null) _viewModel.PropertyChanged -= OnViewModelChanged;
        _viewModel = DataContext as MainViewModel;
        if (_viewModel is not null) _viewModel.PropertyChanged += OnViewModelChanged;
        UpdateQrCode();
    }

    private async void OnOpened(object? sender, EventArgs e)
    {
        _ = ApplyMotionPreferenceAsync();
        if (_viewModel is null) return;
        try { await _viewModel.InitializeAsync(); }
        catch (Exception ex) { _viewModel.StatusMessage = ex.Message; }
    }

    private async Task ApplyMotionPreferenceAsync()
    {
        var token = _viewLifetime.Token;
        var reduced = await MotionPreferences.PrefersReducedMotionAsync(token);
        if (token.IsCancellationRequested) return;
        Classes.Set("motion-enabled", !reduced);
        if (_viewModel is { } viewModel) viewModel.IsMotionAllowed = !reduced;
    }

    private void OnViewModelChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName == nameof(MainViewModel.QrChallengeUrl)) UpdateQrCode();
        if (_viewModel is not { } viewModel) return;
        if (e.PropertyName == nameof(MainViewModel.ActivePage)) viewModel.AdvancedFilters = false;
        // In a small window the draw would otherwise happen below the fold.
        if (e.PropertyName == nameof(MainViewModel.IsRevealing) && viewModel.IsRevealing) ScrollTo(RevealText, margin: 90);
        if (e.PropertyName == nameof(MainViewModel.IsDrawing) && !viewModel.IsDrawing) ScrollTo(HeroActions);
    }

    // Posted, so the control already has its place in the new layout.
    private static void ScrollTo(Control control, double margin = 0) => Dispatcher.UIThread.Post(
        () => control.BringIntoView(new Rect(control.Bounds.Size).Inflate(new Thickness(0, margin))), DispatcherPriority.Background);

    private void UpdateQrCode()
    {
        var challenge = _viewModel?.QrChallengeUrl;
        if (string.Equals(challenge, _renderedQrChallenge, StringComparison.Ordinal)) return;
        _renderedQrChallenge = challenge;
        LoginQrImage.Source = null;
        _qrBitmap?.Dispose();
        _qrBitmap = null;
        if (challenge is not { Length: > 0 and < 4096 } url) return;
        // A login challenge is ephemeral: render in memory, never via the disk artwork cache.
        try
        {
            using var generator = new QRCodeGenerator();
            using var data = generator.CreateQrCode(url, QRCodeGenerator.ECCLevel.Q);
            using var qr = new PngByteQRCode(data);
            using var input = new MemoryStream(qr.GetGraphic(8));
            _qrBitmap = new Bitmap(input);
            LoginQrImage.Source = _qrBitmap;
        }
        catch (QRCoder.Exceptions.DataTooLongException)
        {
            // A character limit alone does not guarantee that UTF-8 data fits QR capacity.
            // Leave the connection controls available so the user can request a new challenge.
        }
    }

    private void OnPreviewKeyDown(object? sender, KeyEventArgs e)
    {
        var isRepeat = _pressedKey == e.Key;
        _pressedKey = e.Key;
        if (_viewModel is not { IsDuelPage: true } viewModel || e.KeyModifiers != KeyModifiers.None) return;
        // Holding a key would otherwise decide a whole duel at once.
        if (isRepeat && e.Key is Key.Left or Key.Right or Key.Back or Key.Enter or Key.Space) e.Handled = true;
        else if (e.Key is Key.Left or Key.Right or Key.Back) e.Handled = viewModel.RunShortcut(e.Key.ToString(), control: false);
    }

    private void OnKeyDown(object? sender, KeyEventArgs e)
    {
        if (_viewModel is not { } viewModel) return;
        var control = e.KeyModifiers.HasFlag(KeyModifiers.Control);
        if (e.Key == Key.F && control)
        {
            viewModel.NavigateCommand.Execute("library");
            SearchBox.Focus();
            SearchBox.SelectAll();
            e.Handled = true;
        }
        else
        {
            var hadFilters = viewModel.AdvancedFilters;
            e.Handled = viewModel.RunShortcut(e.Key.ToString(), control);
            // The focus would otherwise vanish with the panel.
            if (e.Key == Key.Escape && hadFilters && !viewModel.AdvancedFilters) FiltersToggle.Focus(NavigationMethod.Tab);
        }
    }

    private void OnRowKeyDown(object? sender, KeyEventArgs e)
    {
        // Rows keep the focus instead of handing it to their buttons, so the arrows can walk through the list.
        if (e.Source is not ListBoxItem { DataContext: { } game } row) return;
        if (e.Key == Key.Enter && e.KeyModifiers == KeyModifiers.None)
        {
            _viewModel?.SelectGameCommand.Execute(game);
            e.Handled = true;
        }
        // Avalonia only knows the menu key here, and many keyboards do not have one.
        else if (e.Key == Key.F10 && e.KeyModifiers == KeyModifiers.Shift && game is LibraryCardViewModel card)
        {
            ShowRowMenu(row, card);
            e.Handled = true;
        }
    }

    private void OnRowContextRequested(object? sender, ContextRequestedEventArgs e)
    {
        if (e.Source is not Control { DataContext: LibraryCardViewModel card } source) return;
        if (e.TryGetPosition(null, out _)) ShowStatusMenu(source, card, PlacementMode.Pointer);
        else ShowRowMenu(source, card);
        e.Handled = true;
    }

    private void ShowRowMenu(Control row, LibraryCardViewModel card)
    {
        var button = row.GetVisualDescendants().OfType<Button>().FirstOrDefault(option => option.Classes.Contains("status"));
        ShowStatusMenu(button ?? row, card, PlacementMode.BottomEdgeAlignedRight);
    }

    private void OnCardStatusClick(object? sender, RoutedEventArgs e)
    {
        if (sender is Button { DataContext: LibraryCardViewModel card } button) ShowStatusMenu(button, card, PlacementMode.BottomEdgeAlignedRight);
    }

    private void ShowStatusMenu(Control target, LibraryCardViewModel card, PlacementMode placement)
    {
        if (_viewModel is not { } viewModel) return;
        // Built on demand: a menu per row would multiply the cost of scrolling a large library.
        var menu = new MenuFlyout { Placement = placement };
        foreach (var choice in viewModel.StatusChoices)
        {
            if (choice.Value == BacklogStatus.None) menu.Items.Add(new Separator());
            var item = new MenuItem { Header = choice.Label, ToggleType = MenuItemToggleType.Radio, IsChecked = choice.Value == card.Status };
            item.Click += (_, _) =>
            {
                var row = LibraryList.Items.IndexOf(card);
                viewModel.SetBacklogStatus(card, choice.Value);
                FocusRow(row);
            };
            menu.Items.Add(item);
        }

        menu.ShowAt(target);
    }

    // A new status replaces the rows, and the focused one with them. A game that left the filter gives its place to the next.
    private void FocusRow(int row) => Dispatcher.UIThread.Post(() =>
    {
        if (row < 0 || LibraryList.ItemCount == 0) return;
        row = Math.Min(row, LibraryList.ItemCount - 1);
        LibraryList.ScrollIntoView(row);
        LibraryList.ContainerFromIndex(row)?.Focus();
    }, DispatcherPriority.Background);

    protected override void OnClosed(EventArgs e)
    {
        _viewLifetime.Cancel();
        _viewLifetime.Dispose();
        if (_viewModel is not null)
        {
            _viewModel.PropertyChanged -= OnViewModelChanged;
            _viewModel.Dispose();
        }
        LoginQrImage.Source = null;
        _qrBitmap?.Dispose();
        _qrBitmap = null;
        base.OnClosed(e);
        _renderedQrChallenge = null;
    }
}
