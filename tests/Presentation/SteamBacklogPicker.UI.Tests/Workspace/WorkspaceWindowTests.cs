using System.Diagnostics;
using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Data;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Controls;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;
using SteamBacklogPicker.UI.Views;
using WorkspaceTestUtilities;
using Xunit;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.UI.Tests.Workspace;

/// <summary>The real window over the real workspace, driven with the keyboard and with UI Automation.</summary>
[Collection(WpfCollection.Name)]
public sealed class WorkspaceWindowTests
{
    private readonly WpfApplicationFixture _application;

    public WorkspaceWindowTests(WpfApplicationFixture application) => _application = application;

    [Fact]
    public Task EveryPage_ShouldFitTheSmallestWindowAndNameItsControls() => RunAsync(async app =>
    {
        await app.Workspace.DrawAsync();
        foreach (var page in new[] { "discover", "duel", "library", "insights", "history", "settings" })
        {
            app.Open(page);
            app.ViewModel.AdvancedFilters = app.ViewModel.ShowsFilters;
            Check(page);
        }
        app.Open("duel");
        app.ViewModel.StartDuelCommand.Execute(null);
        Check("running duel");
        while (app.ViewModel.IsDuelRunning) app.ViewModel.ChooseDuelCommand.Execute("left");
        Check("finished duel");

        app.BindingErrors.Should().BeEmpty();
        BindingOperations.SetBinding(app.Window, FrameworkElement.TagProperty, new Binding("NoSuchProperty"));
        app.Settle();
        app.BindingErrors.Should().ContainSingle("otherwise an empty list would prove nothing");

        void Check(string page)
        {
            app.Settle();
            var controls = Descendants(app.Window).OfType<FrameworkElement>()
                .Where(control => control is TextBlock or ButtonBase or ComboBox or TextBox && control.IsVisible)
                .Where(control => Ancestors(control).All(ancestor => ancestor is not ScrollBar and not ComboBox)).ToArray();
            controls.Where(IsCutHorizontally).Select(Describe).Should().BeEmpty($"nothing on the {page} page may be cut");
            controls.Where(control => control is not TextBlock && string.IsNullOrWhiteSpace(UIElementAutomationPeer.CreatePeerForElement(control).GetName()))
                .Select(Describe).Should().BeEmpty($"a screen reader needs a name for every control of the {page} page");
        }
    });

    [Fact]
    public Task ModeChips_ShouldFollowAssistiveTechnology() => RunAsync(app =>
    {
        var picker = app.Find<DrawModePicker>("DrawModePicker");
        var chips = Descendants(picker).OfType<RadioButton>().ToArray();
        chips.Should().HaveCount(Enum.GetValues<DrawMode>().Length);
        var chip = chips.Single(option => ((DrawModeViewModel)option.DataContext).Mode == DrawMode.NeverPlayed);

        // Screen readers and voice control select a radio button. They never click it.
        ((ISelectionItemProvider)UIElementAutomationPeer.CreatePeerForElement(chip).GetPattern(PatternInterface.SelectionItem)).Select();
        app.Settle();

        app.ViewModel.Preferences.DrawMode.Should().Be(DrawMode.NeverPlayed);
        app.ViewModel.DrawableGameCount.Should().Be(4);
        chips.Single(option => option.IsChecked == true).Should().BeSameAs(chip);
        app.ViewModel.SelectDrawModeCommand.Execute(app.Workspace.Mode(DrawMode.Curated));
        app.Settle();
        ((DrawModeViewModel)chips.Single(option => option.IsChecked == true).DataContext).Mode.Should().Be(DrawMode.Curated);
        return Task.CompletedTask;
    });

    [Fact]
    public Task Library_ShouldBeUsableWithTheKeyboardAlone() => RunAsync(app =>
    {
        app.Open("library");
        app.Find<ComboBox>("SortBox").Focus();
        app.Press(Key.Tab);
        app.FocusedRow().Should().Be("Alder");
        app.Press(Key.Down);
        app.FocusedRow().Should().Be("Birch");

        app.Press(Key.Apps);
        app.OpenMenuItems().Should().HaveCount(6);
        app.Press(Key.Enter);
        app.OpenMenuItems().Should().BeEmpty();
        app.ViewModel.VisibleGames[1].Status.Should().Be(BacklogStatus.WantToPlay);
        app.FocusedRow().Should().Be("Birch", "the row was replaced, but the user has not left it");

        app.Press(Key.Apps);
        app.OpenMenuItems().Single(item => item.IsChecked).Header.Should().Be("Want to play");
        app.Press(Key.Down);
        app.Press(Key.Down);
        app.Press(Key.Enter);
        app.ViewModel.VisibleGames.Should().NotContain(card => card.Title == "Birch", "completed games leave the default filter");
        app.FocusedRow().Should().Be("Cedar", "the next game takes the place of the one that left");
        app.Press(Key.Tab);
        Keyboard.FocusedElement.Should().BeOfType<Button>().Which.Name.Should().Be("StatusButton", "the row itself already opens the game");
        app.Press(Key.Tab);
        app.Find<UIElement>("UndoStatusButton").IsKeyboardFocused.Should().BeTrue("one Tab leaves the list, no matter how long it is");
        app.Press(Key.Apps);
        app.OpenMenuItems().Should().BeEmpty();
        app.Find<ListBox>("LibraryList").ItemContainerGenerator.ContainerFromIndex(1).Should().BeOfType<ListBoxItem>().Which.Focus();

        app.Press(Key.Enter);
        app.ViewModel.IsDiscoverPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be("Cedar");
        return Task.CompletedTask;
    });

    [Fact]
    public Task RowMenu_ShouldClassifyAGameWithoutLeavingTheLibrary() => RunAsync(app =>
    {
        app.Open("library");
        var selected = app.ViewModel.SelectedGame.Title;
        Button StatusButton() => Descendants(app.Find<ListBox>("LibraryList")).OfType<Button>()
            .Single(button => button.Name == "StatusButton" && ((LibraryCardViewModel)button.DataContext).Title == "Cedar");

        app.Click(StatusButton());
        app.OpenMenuItems().Should().HaveCount(6);
        app.Press(Key.Escape);
        app.OpenMenuItems().Should().BeEmpty();
        app.Click(StatusButton());
        app.Click(app.OpenMenuItems().Single(item => Equals(item.Header, "Playing")));

        app.ViewModel.VisibleGames[2].Title.Should().Be("Cedar");
        app.ViewModel.VisibleGames[2].Status.Should().Be(BacklogStatus.Playing);
        app.ViewModel.IsLibraryPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be(selected);
        return Task.CompletedTask;
    });

    [Fact]
    public Task History_ShouldOpenAGameWithTheKeyboard() => RunAsync(async app =>
    {
        await app.Workspace.DrawAsync();
        var drawn = app.ViewModel.SelectedGame.Title;
        app.ViewModel.SelectGameCommand.Execute(app.ViewModel.VisibleGames.First(card => card.Title != drawn));
        app.Open("history");
        ((ListBoxItem)app.Find<ListBox>("HistoryList").ItemContainerGenerator.ContainerFromIndex(0)).Focus();

        app.Press(Key.Enter);

        app.ViewModel.IsDiscoverPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be(drawn);
    });

    [Fact]
    public Task Duel_ShouldBePlayableWithTheKeyboard() => RunAsync(app =>
    {
        app.Open("duel");
        var page = app.Find<DuelPage>("DuelPage");
        ((Button)page.FindName("StartButton")).Focus();
        app.Press(Key.Enter);
        ((UIElement)page.FindName("RunningState")).IsVisible.Should().BeTrue();
        ((UIElement)page.FindName("LeftCard")).IsKeyboardFocused.Should().BeTrue("the start button took the focus along when it disappeared");
        var loser = app.ViewModel.DuelRight!.Title;

        app.Press(Key.Left);

        app.ViewModel.DuelCompletion.Should().BeApproximately(1 / 7d, 0.001);
        app.ViewModel.DuelRight!.Title.Should().NotBe(loser);
        app.Press(Key.Back);
        app.ViewModel.DuelRight!.Title.Should().Be(loser, "Backspace takes the choice back");

        app.Press(Key.Right, presses: 5);
        app.ViewModel.DuelCompletion.Should().BeApproximately(1 / 7d, 0.001, "a held key counts once");
        app.Press(Key.Enter, presses: 5);
        app.ViewModel.DuelCompletion.Should().BeApproximately(2 / 7d, 0.001, "also when it presses the focused card");

        for (var match = 0; match < 5; match++) app.Press(Key.Right);
        ((UIElement)page.FindName("FinishedState")).IsVisible.Should().BeTrue();
        ((UIElement)page.FindName("ChampionDetailsButton")).IsKeyboardFocused.Should().BeTrue();
        ((TextBlock)page.FindName("ChampionTitle")).Text.Should().Be(app.ViewModel.DuelChampion!.Title);
        return Task.CompletedTask;
    });

    [Fact]
    public Task InsightBars_ShouldOpenTheGamesTheyCount() => RunAsync(app =>
    {
        app.Open("insights");
        var bars = (ItemsControl)app.Find<InsightsPage>("InsightsPage").FindName("PlaytimeBars");
        var row = Descendants(bars).OfType<Button>().First();
        ((InsightBar)row.DataContext).Label.Should().Be("Never opened");

        app.Click(row);

        app.ViewModel.IsLibraryPage.Should().BeTrue();
        app.Find<ListBox>("LibraryList").Items.Count.Should().Be(4);
        app.ViewModel.HasAdvancedFilterCount.Should().BeTrue("the filter has to be easy to find and remove");
        return Task.CompletedTask;
    });

    [Fact]
    public Task Escape_ShouldCloseTheFiltersAndReturnTheFocus() => RunAsync(app =>
    {
        app.ViewModel.AdvancedFilters = true;
        app.Settle();
        var terms = app.Find<ComboBox>("TermFilterBox");
        terms.Focus();

        app.Press(Key.Escape);

        app.ViewModel.AdvancedFilters.Should().BeFalse();
        app.Find<UIElement>("AdvancedFiltersPanel").IsVisible.Should().BeFalse();
        app.Find<UIElement>("FiltersButton").IsKeyboardFocused.Should().BeTrue();

        app.Open("library");
        var sort = app.Find<ComboBox>("SortBox");
        sort.Focus();
        sort.IsDropDownOpen = true;
        app.Settle();
        app.Press(Key.Escape);
        sort.IsDropDownOpen.Should().BeFalse("the shortcut must not keep the key from an open list");
        return Task.CompletedTask;
    });

    [Fact]
    public Task Escape_ShouldCloseAnOpenListBeforeTheFilters() => RunAsync(app =>
    {
        app.ViewModel.AdvancedFilters = true;
        app.Settle();
        var terms = app.Find<ComboBox>("TermFilterBox");
        terms.Focus();
        terms.IsDropDownOpen = true;
        app.Settle();

        app.Press(Key.Escape);
        terms.IsDropDownOpen.Should().BeFalse();
        app.ViewModel.AdvancedFilters.Should().BeTrue("the list was in front of the filters");

        app.Press(Key.Escape);
        app.ViewModel.AdvancedFilters.Should().BeFalse();
        app.Find<UIElement>("FiltersButton").IsKeyboardFocused.Should().BeTrue();
        return Task.CompletedTask;
    });

    [Fact]
    public Task SearchPlaceholder_ShouldGiveWayToTheFirstLetter() => RunAsync(app =>
    {
        app.Open("library");
        var placeholder = Descendants((DependencyObject)app.Find<TextBox>("SearchBox").Parent).OfType<TextBlock>()
            .Single(text => text.Text == app.Workspace.Localization.GetString("Workspace_Search"));
        placeholder.IsVisible.Should().BeTrue();

        app.Find<TextBox>("SearchBox").Text = "c";
        app.Settle();
        placeholder.IsVisible.Should().BeFalse("only the search waits for a pause in the typing");

        app.Find<TextBox>("SearchBox").Clear();
        app.Settle();
        placeholder.IsVisible.Should().BeTrue();
        return Task.CompletedTask;
    });

    [Fact]
    public Task ClosedLists_ShouldFollowTheLanguage() => RunAsync(async app =>
    {
        app.Open("library");
        var status = app.Find<ComboBox>("BacklogFilterBox");
        var sort = app.Find<ComboBox>("SortBox");
        ShownText(status).Should().Be("To play");
        sort.SelectedItem = sort.Items.Cast<Choice<LibrarySort>>().Single(choice => choice.Value == LibrarySort.MostPlayed);
        app.ViewModel.VisibleGames[0].Title.Should().Be("Elm");

        await app.Workspace.ChangeLanguageAsync("pt-BR");
        app.Settle();

        ShownText(status).Should().Be("Para jogar");
        ShownText(sort).Should().Be("Mais jogados");
        app.ViewModel.BacklogFilter.Should().Be("active");
        app.ViewModel.VisibleGames[0].Title.Should().Be("Elm");
        Descendants(app.Find<UIElement>("LibraryNavigation")).OfType<TextBlock>().Single().Text.Should().Be("Biblioteca");

        static string ShownText(ComboBox box) => Descendants(box).OfType<TextBlock>().First().Text;
    });

    [Fact]
    public Task Reveal_ShouldTakeThePlaceOfTheGameUntilTheDrawEnds() => RunAsync(async app =>
    {
        app.ViewModel.IsMotionAllowed = true;
        var stage = app.Find<UIElement>("RevealStage");
        stage.IsVisible.Should().BeFalse();

        app.ViewModel.RunShortcut("D", control: true).Should().BeTrue();
        await WaitUntilAsync(() => app.ViewModel.IsRevealing);
        app.Settle();
        stage.IsVisible.Should().BeTrue();
        app.Find<TextBlock>("RevealText").Text.Should().NotBeNullOrEmpty();
        app.IsInsidePage(app.Find<TextBlock>("RevealText")).Should().BeTrue("suspense below the fold is just a delay");

        await WaitUntilAsync(() => !app.ViewModel.IsDrawing);
        app.Settle();
        stage.IsVisible.Should().BeFalse();
        app.Find<UIElement>("SelectedGameCard").IsVisible.Should().BeTrue();
        app.Find<TextBlock>("DrawSummaryText").Text.Should().Be("Drawn from 8 games.");
        app.IsInsidePage(app.Find<FrameworkElement>("HeroActions")).Should().BeTrue("the result needs its play button in sight");
    });

    [Fact]
    public Task BarPanel_ShouldKeepTheValueNextToTheTip() => _application.RunAsync(() =>
    {
        static BarPanel Bar(double fraction) => new()
        {
            Fraction = fraction,
            Children = { new Border(), new Border { Width = 20 } },
        };
        var bars = new[] { Bar(1), Bar(0.5), Bar(0.0001), Bar(0) };
        foreach (var bar in bars)
        {
            bar.Measure(new Size(200, 18));
            bar.Arrange(new Rect(0, 0, 200, 18));
        }
        bars.Select(bar => bar.Children[0].RenderSize.Width).Should().Equal(172, 86, 2, 0);
        bars.Select(bar => VisualTreeHelper.GetOffset(bar.Children[1]).X).Should().Equal(180, 94, 10, 0);
        return Task.CompletedTask;
    });

    [Fact]
    public Task Artwork_ShouldFillItsPlaceFromTheCenterWithoutAskingForSpace() => _application.RunAsync(() =>
    {
        // Three vertical stripes, much wider than the place that shows them.
        var stripes = new DrawingGroup();
        foreach (var (color, index) in new[] { Brushes.Red, Brushes.Lime, Brushes.Blue }.Select((color, index) => (color, index)))
            stripes.Children.Add(new GeometryDrawing(color, null, new RectangleGeometry(new Rect(index * 100, 0, 100, 100))));
        var artwork = new CachedArtwork { Source = new DrawingImage(stripes) };

        artwork.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        artwork.DesiredSize.Should().Be(new Size(0, 0), "a picture that arrives late must not move the page");
        artwork.Arrange(new Rect(0, 0, 60, 60));
        artwork.RenderSize.Should().Be(new Size(60, 60));

        var bitmap = new RenderTargetBitmap(60, 60, 96, 96, PixelFormats.Pbgra32);
        bitmap.Render(artwork);
        foreach (var point in new[] { new Int32Rect(2, 2, 1, 1), new Int32Rect(30, 30, 1, 1), new Int32Rect(57, 57, 1, 1) })
        {
            var pixel = new byte[4];
            bitmap.CopyPixels(point, pixel, 4, 0);
            pixel.Should().Equal(new byte[] { 0, 255, 0, 255 }, "the middle of the picture shows at {0}", point);
        }
        return Task.CompletedTask;
    });

    private Task RunAsync(Func<WindowFixture, Task> test) => _application.RunAsync(async () =>
    {
        using var app = await WindowFixture.OpenAsync();
        await test(app);
    });

    private static bool IsCutHorizontally(FrameworkElement element)
    {
        if (LayoutInformation.GetLayoutClip(element) is { } clip && clip.Bounds.Width < element.RenderSize.Width - 0.5) return true;
        return Ancestors(element).OfType<ScrollContentPresenter>().Any(viewport =>
        {
            var bounds = element.TransformToAncestor(viewport).TransformBounds(new Rect(element.RenderSize));
            return bounds.Left < -0.5 || bounds.Right > viewport.RenderSize.Width + 0.5;
        });
    }

    private static string Describe(FrameworkElement element) => $"{element.GetType().Name} {element.Name} {(element as TextBlock)?.Text}".TrimEnd();

    private static IEnumerable<DependencyObject> Descendants(DependencyObject root)
    {
        for (var index = 0; index < VisualTreeHelper.GetChildrenCount(root); index++)
        {
            var child = VisualTreeHelper.GetChild(root, index);
            yield return child;
            foreach (var nested in Descendants(child)) yield return nested;
        }
    }

    private static IEnumerable<DependencyObject> Ancestors(DependencyObject element)
    {
        for (var parent = VisualTreeHelper.GetParent(element); parent is not null; parent = VisualTreeHelper.GetParent(parent)) yield return parent;
    }

    /// <summary>The window at its minimum size, where layout problems show up first.</summary>
    private sealed class WindowFixture : IDisposable
    {
        private readonly BindingErrorListener _listener = new();

        private WindowFixture(WorkspaceFixture workspace)
        {
            Workspace = workspace;
            PresentationTraceSources.Refresh();
            PresentationTraceSources.DataBindingSource.Switch.Level = SourceLevels.Warning;
            PresentationTraceSources.DataBindingSource.Listeners.Add(_listener);
            workspace.Localization.ResourcesChanged += App.OnLocalizationResourcesChanged;
            App.OnLocalizationResourcesChanged(this, workspace.Localization.GetAllStrings());
            Window = new MainWindow(workspace.ViewModel) { WindowStartupLocation = WindowStartupLocation.Manual, Left = 0, Top = 0 };
            (Window.Width, Window.Height) = (Window.MinWidth, Window.MinHeight);
            Window.Show();
            Settle();
        }

        public WorkspaceFixture Workspace { get; }

        public MainWindow Window { get; }

        public MainViewModel ViewModel => Workspace.ViewModel;

        public IReadOnlyList<string> BindingErrors => _listener.Messages;

        public static async Task<WindowFixture> OpenAsync()
        {
            var app = new WindowFixture(await WorkspaceFixture.OpenAsync(SampleLibrary()));
            // Opening the window reads the motion preference and refreshes the library.
            await WaitUntilAsync(() => !app.ViewModel.IsRefreshing);
            app.ViewModel.IsMotionAllowed = false;
            app.Settle();
            return app;
        }

        public T Find<T>(string name) where T : class => (T)Window.FindName(name);

        public void Open(string page)
        {
            ViewModel.NavigateCommand.Execute(page);
            Settle();
        }

        public void Settle() => Window.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);

        /// <summary>Holds the key down for some presses, as the keyboard repeats it, and releases it.</summary>
        public void Press(Key key, int presses = 1)
        {
            for (var press = 0; press < presses; press++) Send(Keyboard.PreviewKeyDownEvent);
            Send(Keyboard.PreviewKeyUpEvent);

            void Send(RoutedEvent stage)
            {
                var source = PresentationSource.FromDependencyObject(Keyboard.FocusedElement as DependencyObject ?? Window)!;
                InputManager.Current.ProcessInput(new KeyEventArgs(Keyboard.PrimaryDevice, source, Environment.TickCount, key) { RoutedEvent = stage });
                Settle();
            }
        }

        public void Click(UIElement control)
        {
            ((IInvokeProvider)UIElementAutomationPeer.CreatePeerForElement(control).GetPattern(PatternInterface.Invoke)).Invoke();
            Settle();
        }

        public string? FocusedRow() => (Keyboard.FocusedElement as ListBoxItem)?.DataContext.ToString();

        // Menus live in windows of their own.
        public MenuItem[] OpenMenuItems() => PresentationSource.CurrentSources.OfType<HwndSource>().Select(source => source.RootVisual)
            .Where(root => root is UIElement { IsVisible: true } and not System.Windows.Window).SelectMany(Descendants).OfType<MenuItem>().ToArray();

        public bool IsInsidePage(FrameworkElement control)
        {
            var page = Find<ScrollViewer>("DiscoverPage");
            var bounds = control.TransformToAncestor(page).TransformBounds(new Rect(control.RenderSize));
            return bounds.Top >= -0.5 && bounds.Bottom <= page.ActualHeight + 0.5;
        }

        public void Dispose()
        {
            PresentationTraceSources.DataBindingSource.Listeners.Remove(_listener);
            Workspace.Localization.ResourcesChanged -= App.OnLocalizationResourcesChanged;
            Window.Close();
            Workspace.Dispose();
        }
    }

    private sealed class BindingErrorListener : TraceListener
    {
        public List<string> Messages { get; } = new();

        public override void Write(string? message)
        {
        }

        public override void WriteLine(string? message) => Messages.Add(message ?? string.Empty);
    }
}
