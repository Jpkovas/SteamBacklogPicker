using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Avalonia;
using Avalonia.Automation.Peers;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Media;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.Linux.Controls;
using SteamBacklogPicker.Linux.Views;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

/// <summary>The real window over the real workspace, driven with the mouse and the keyboard.</summary>
public sealed class WorkspaceWindowTests
{
    [AvaloniaFact]
    public async Task ModeChips_ShouldSelectAModeAndStaySelected()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        var chips = app.Window.FindControl<DrawModePicker>("DrawModePicker")!.GetVisualDescendants().OfType<RadioButton>().ToArray();
        chips.Should().HaveCount(Enum.GetValues<DrawMode>().Length);
        var chip = chips.Single(option => ((DrawModeViewModel)option.DataContext!).Mode == DrawMode.NeverPlayed);

        app.Click(chip);

        chip.IsChecked.Should().BeTrue();
        chips.Count(option => option.IsChecked == true).Should().Be(1);
        app.ViewModel.DrawableGameCount.Should().Be(4);
        app.Click(chip);
        chip.IsChecked.Should().BeTrue("clicking the current mode is not a way to have none");
        app.Execute("DuelNavigation");
        app.Page<DuelPage>("DuelPage").GetVisualDescendants().OfType<RadioButton>()
            .Single(option => option.IsChecked == true).DataContext.Should().Be(chip.DataContext, "both pages show the same mode");
    }

    [AvaloniaFact]
    public async Task Duel_ShouldBePlayableWithTheKeyboard()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Press(Key.D2, PhysicalKey.Digit2, RawInputModifiers.Control);
        var page = app.Page<DuelPage>("DuelPage");
        page.IsEffectivelyVisible.Should().BeTrue();
        page.FindControl<Button>("StartButton")!.Focus();
        app.Press(Key.Enter, PhysicalKey.Enter);
        page.FindControl<Control>("RunningState")!.IsEffectivelyVisible.Should().BeTrue();
        var loser = app.ViewModel.DuelRight!.Title;

        app.Press(Key.Left, PhysicalKey.ArrowLeft);

        app.ViewModel.DuelCompletion.Should().BeApproximately(1 / 7d, 0.001);
        app.ViewModel.DuelRight!.Title.Should().NotBe(loser);
        app.Press(Key.Back, PhysicalKey.Backspace);
        app.ViewModel.DuelRight!.Title.Should().Be(loser, "Backspace takes the choice back");

        for (var repeat = 0; repeat < 5; repeat++) app.Window.KeyPress(Key.Right, RawInputModifiers.None, PhysicalKey.ArrowRight, null);
        app.ViewModel.DuelCompletion.Should().BeApproximately(1 / 7d, 0.001, "a held key counts once");
        app.Window.KeyRelease(Key.Right, RawInputModifiers.None, PhysicalKey.ArrowRight, null);

        for (var match = 0; match < 6; match++) app.Press(Key.Right, PhysicalKey.ArrowRight);
        page.FindControl<Control>("FinishedState")!.IsEffectivelyVisible.Should().BeTrue();
        page.IsKeyboardFocusWithin.Should().BeTrue("the focus follows the duel instead of vanishing with a hidden button");
        page.FindControl<TextBlock>("ChampionTitle")!.Text.Should().Be(app.ViewModel.DuelChampion!.Title);
    }

    [AvaloniaFact]
    public async Task Duel_ShouldBePlayableWithTheMouseAndLeadToTheGame()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("DuelNavigation");
        var page = app.Page<DuelPage>("DuelPage");
        app.Click(page.FindControl<Button>("StartButton")!);
        for (var match = 0; match < 7; match++) app.Click(page.FindControl<Button>(match % 2 == 0 ? "LeftCard" : "RightCard")!);
        var champion = app.ViewModel.DuelChampion!;
        var installed = champion.Entry.InstallState == InstallState.Installed;
        page.FindControl<Button>("ChampionLaunchButton")!.IsEffectivelyVisible.Should().Be(installed);
        page.FindControl<Button>("ChampionInstallButton")!.IsEffectivelyVisible.Should().Be(!installed);

        app.Click(page.FindControl<Button>(installed ? "ChampionLaunchButton" : "ChampionInstallButton")!);
        app.Workspace.StartedUris.Should().Equal($"steam://{(installed ? "run" : "install")}/{champion.AppId}");

        app.Click(page.FindControl<Button>("ChampionDetailsButton")!);
        app.ViewModel.IsDiscoverPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be(champion.Title);
    }

    [AvaloniaFact]
    public async Task InsightBars_ShouldOpenTheGamesTheyCount()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("InsightsNavigation");
        var bars = app.Page<InsightsPage>("InsightsPage").FindControl<ItemsControl>("PlaytimeBars")!;
        var row = bars.GetVisualDescendants().OfType<Button>().First();
        var bar = (InsightBar)row.DataContext!;
        bar.Label.Should().Be("Never opened");

        app.Click(row);

        app.ViewModel.IsLibraryPage.Should().BeTrue();
        app.ViewModel.VisibleGames.Should().HaveCount(4);
        bar.Value.Should().Be("4");
        app.Window.FindControl<ListBox>("LibraryList")!.ItemCount.Should().Be(4);
        app.Window.FindControl<Control>("AdvancedFilterBadge")!.IsEffectivelyVisible.Should().BeTrue("the filter has to be easy to find and remove");
    }

    [AvaloniaFact]
    public async Task RowMenu_ShouldClassifyAGameWithoutLeavingTheLibrary()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("LibraryNavigation");
        var selected = app.ViewModel.SelectedGame.Title;
        Button StatusButton() => app.Window.FindControl<ListBox>("LibraryList")!.GetVisualDescendants().OfType<Button>()
            .Single(button => button.Classes.Contains("status") && ((LibraryCardViewModel)button.DataContext!).Title == "Cedar");
        StatusButton().Classes.Should().NotContain("classified");

        app.Click(StatusButton());
        var item = app.OpenMenuItems().Single(option => Equals(option.Header, "Want to play"));
        item.IsChecked.Should().BeFalse();
        app.Click(item);

        app.ViewModel.VisibleGames.Single(card => card.Title == "Cedar").Status.Should().Be(BacklogStatus.WantToPlay);
        app.ViewModel.SelectedGame.Title.Should().Be(selected);
        app.ViewModel.IsLibraryPage.Should().BeTrue();
        StatusButton().Classes.Should().Contain("classified");
        app.Click(StatusButton());
        app.OpenMenuItems().Single(option => option.IsChecked).Header.Should().Be("Want to play");
    }

    [AvaloniaTheory]
    [InlineData(Key.Apps, PhysicalKey.ContextMenu, RawInputModifiers.None)]
    [InlineData(Key.F10, PhysicalKey.F10, RawInputModifiers.Shift)]
    public async Task Library_ShouldBeUsableWithTheKeyboardAlone(Key menuKey, PhysicalKey menuPhysicalKey, RawInputModifiers menuModifiers)
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("LibraryNavigation");
        app.Window.FindControl<ComboBox>("SortBox")!.Focus();
        app.Press(Key.Tab, PhysicalKey.Tab);
        app.FocusedRow().Should().Be("Alder");
        app.Press(Key.Down, PhysicalKey.ArrowDown);
        app.FocusedRow().Should().Be("Birch");

        app.Press(menuKey, menuPhysicalKey, menuModifiers);
        app.OpenMenuItems().Should().HaveCount(6);
        app.Press(Key.Enter, PhysicalKey.Enter);
        app.ViewModel.VisibleGames[1].Status.Should().Be(BacklogStatus.WantToPlay);
        app.FocusedRow().Should().Be("Birch", "the row was replaced, but the user has not left it");

        app.Press(menuKey, menuPhysicalKey, menuModifiers);
        for (var step = 0; step < 2; step++) app.Press(Key.Down, PhysicalKey.ArrowDown);
        app.Press(Key.Enter, PhysicalKey.Enter);
        app.ViewModel.VisibleGames.Should().NotContain(card => card.Title == "Birch", "completed games leave the default filter");
        app.FocusedRow().Should().Be("Cedar", "the next game takes the place of the one that left");
        app.Press(Key.Tab, PhysicalKey.Tab);
        app.Window.FindControl<Button>("UndoStatusButton")!.IsFocused.Should().BeTrue("one Tab leaves the list, no matter how long it is");
        app.Window.FindControl<ListBox>("LibraryList")!.ContainerFromIndex(1)!.Focus();

        app.Press(Key.Enter, PhysicalKey.Enter);
        app.ViewModel.IsDiscoverPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be("Cedar");
    }

    [AvaloniaFact]
    public async Task RightClick_ShouldOpenTheMenuOfTheRowUnderThePointer()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("LibraryNavigation");
        var row = app.Window.FindControl<ListBox>("LibraryList")!.ContainerFromIndex(2)!;

        app.Click(row, MouseButton.Right);
        app.Click(app.OpenMenuItems().Single(option => Equals(option.Header, "Playing")));

        app.ViewModel.VisibleGames[2].Title.Should().Be("Cedar");
        app.ViewModel.VisibleGames[2].Status.Should().Be(BacklogStatus.Playing);
        app.ViewModel.IsLibraryPage.Should().BeTrue();
    }

    [AvaloniaTheory]
    [InlineData(":pointerover")]
    [InlineData(":pressed")]
    [InlineData(":selected")]
    public async Task Row_ShouldLeaveTheHighlightToItsCard(string state)
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("LibraryNavigation");
        var row = (ListBoxItem)app.Window.FindControl<ListBox>("LibraryList")!.ContainerFromIndex(1)!;
        var center = row.TranslatePoint(new Point(row.Bounds.Width / 2, row.Bounds.Height / 2), app.Window)!.Value;

        if (state == ":selected") row.IsSelected = true;
        else app.Window.MouseMove(center);
        if (state == ":pressed") app.Window.MouseDown(center, MouseButton.Left);
        app.Settle();

        row.Classes.Should().Contain(state);
        row.GetVisualDescendants().OfType<ContentPresenter>().First().Background
            .Should().BeAssignableTo<ISolidColorBrush>().Which.Color.A.Should().Be(0, "the item also covers the gap between two rows");
    }

    [AvaloniaTheory]
    [InlineData(":pointerover")]
    [InlineData(":pressed")]
    [InlineData(":disabled")]
    public async Task Controls_ShouldAnswerWithTheColorsOfTheApp(string state)
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        await app.Workspace.DrawAsync();
        app.Window.FindControl<ToggleButton>("FiltersToggle")!.IsChecked = true;
        var gray = new List<string>();
        foreach (var page in new[] { "DiscoverNavigation", "DuelNavigation", "LibraryNavigation", "InsightsNavigation", "HistoryNavigation", "SettingsNavigation" })
        {
            app.Execute(page);
            var controls = app.Window.GetVisualDescendants().OfType<TemplatedControl>()
                .Where(control => control is ComboBox or Button and not CheckBox && control.TemplatedParent is null && control.IsEffectivelyVisible).ToArray();
            controls.Should().NotBeEmpty();
            foreach (var control in controls) ((IPseudoClasses)control.Classes).Set(state, true);
            app.Settle();
            gray.AddRange(controls.Where(control => PaintedColors(control).Any(color => color.R == color.G && color.G == color.B))
                .Select(control => $"{page}: {control.GetType().Name} {control.Name} {string.Join('.', control.Classes)}"));
        }

        string.Join(Environment.NewLine, gray.Distinct()).Should().BeEmpty("the theme answers with neutral grays, which look foreign on this palette");
    }

    [AvaloniaTheory]
    [InlineData("DuelNavigation")]
    [InlineData("OwnedOwnershipButton")]
    public async Task Choice_ShouldShowWhileThePointerIsStillOnIt(string name)
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        var button = app.Window.FindControl<Button>(name)!;

        app.Click(button);

        button.Classes.Should().Contain("active").And.Contain(":pointerover");
        PaintedColors(button).Should().Equal(((ISolidColorBrush)button.Background!).Color);
    }

    private static IEnumerable<Color> PaintedColors(TemplatedControl control) => control.GetVisualDescendants().OfType<Control>()
        .Where(part => part.TemplatedParent == control && part.IsVisible)
        .SelectMany(part => part switch
        {
            ContentPresenter presenter => new[] { presenter.Background, presenter.BorderThickness == default ? null : presenter.BorderBrush },
            Border border => [border.Background, border.BorderThickness == default ? null : border.BorderBrush],
            _ => []
        })
        .OfType<ISolidColorBrush>().Select(brush => brush.Color).Where(color => color.A > 0);

    [AvaloniaFact]
    public async Task History_ShouldOpenAGameWithTheKeyboard()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        await app.Workspace.DrawAsync();
        var drawn = app.ViewModel.SelectedGame.Title;
        app.ViewModel.SelectGameCommand.Execute(app.ViewModel.VisibleGames.First(card => card.Title != drawn));
        app.Execute("HistoryNavigation");
        app.Window.FindControl<ListBox>("HistoryList")!.ContainerFromIndex(0)!.Focus();

        app.Press(Key.Enter, PhysicalKey.Enter);

        app.ViewModel.IsDiscoverPage.Should().BeTrue();
        app.ViewModel.SelectedGame.Title.Should().Be(drawn);
    }

    [AvaloniaFact]
    public async Task Escape_ShouldCloseTheFiltersAndReturnTheFocus()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.ViewModel.AdvancedFilters = true;
        app.Settle();
        app.Window.FindControl<ComboBox>("TermFilterBox")!.Focus();

        app.Press(Key.Escape, PhysicalKey.Escape);

        app.ViewModel.AdvancedFilters.Should().BeFalse();
        app.Window.FindControl<Control>("FiltersToggle")!.IsFocused.Should().BeTrue("the focus would otherwise vanish with the panel");

        app.Execute("LibraryNavigation");
        var sort = app.Window.FindControl<ComboBox>("SortBox")!;
        sort.Focus();
        app.Press(Key.Escape, PhysicalKey.Escape);
        sort.IsFocused.Should().BeTrue("nothing was open, so nothing moves");
        sort.IsDropDownOpen = true;
        app.Settle();
        app.Press(Key.Escape, PhysicalKey.Escape);
        sort.IsDropDownOpen.Should().BeFalse("the shortcut must not keep the key from an open list");
    }

    [AvaloniaFact]
    public async Task Escape_ShouldCloseAnOpenListBeforeTheFilters()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.ViewModel.AdvancedFilters = true;
        app.Settle();
        var terms = app.Window.FindControl<ComboBox>("TermFilterBox")!;
        terms.Focus();
        terms.IsDropDownOpen = true;
        app.Settle();

        app.Press(Key.Escape, PhysicalKey.Escape);
        terms.IsDropDownOpen.Should().BeFalse();
        app.ViewModel.AdvancedFilters.Should().BeTrue("the list was in front of the filters");

        app.Press(Key.Escape, PhysicalKey.Escape);
        app.ViewModel.AdvancedFilters.Should().BeFalse();
        app.Window.FindControl<Control>("FiltersToggle")!.IsFocused.Should().BeTrue();
    }

    [AvaloniaFact]
    public async Task ClosedLists_ShouldFollowTheLanguage()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("LibraryNavigation");
        var status = app.Window.FindControl<ComboBox>("BacklogFilterBox")!;
        var sort = app.Window.FindControl<ComboBox>("SortBox")!;
        status.SelectionBoxItem!.ToString().Should().Be("To play");
        sort.SelectedItem = sort.Items.Cast<Choice<LibrarySort>>().Single(choice => choice.Value == LibrarySort.MostPlayed);
        app.ViewModel.VisibleGames[0].Title.Should().Be("Elm");

        await app.Workspace.ChangeLanguageAsync("pt-BR");
        app.Settle();

        status.SelectionBoxItem!.ToString().Should().Be("Para jogar");
        sort.SelectionBoxItem!.ToString().Should().Be("Mais jogados");
        app.ViewModel.BacklogFilter.Should().Be("active");
        app.ViewModel.VisibleGames[0].Title.Should().Be("Elm");
    }

    [AvaloniaFact]
    public async Task Reveal_ShouldTakeThePlaceOfTheGameUntilTheDrawEnds()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.ViewModel.IsMotionAllowed = true;
        var stage = app.Window.FindControl<Control>("RevealStage")!;
        stage.IsEffectivelyVisible.Should().BeFalse();

        app.Press(Key.D, PhysicalKey.D, RawInputModifiers.Control);
        await WaitUntilAsync(() => app.ViewModel.IsRevealing);
        app.Settle();
        stage.IsEffectivelyVisible.Should().BeTrue();
        app.Window.FindControl<TextBlock>("RevealText")!.Text.Should().NotBeNullOrEmpty();
        app.IsInsidePage(app.Window.FindControl<TextBlock>("RevealText")!).Should().BeTrue("suspense below the fold is just a delay");

        await WaitUntilAsync(() => !app.ViewModel.IsDrawing);
        app.Settle();
        stage.IsEffectivelyVisible.Should().BeFalse();
        app.Window.FindControl<Control>("HeroPanel")!.IsEffectivelyVisible.Should().BeTrue();
        app.Window.FindControl<TextBlock>("DrawSummaryText")!.Text.Should().Be("Drawn from 8 games.");
        app.IsInsidePage(app.Window.FindControl<Control>("HeroActions")!).Should().BeTrue("the result needs its play button in sight");
    }

    [AvaloniaFact]
    public void BarPanel_ShouldKeepTheValueNextToTheTip()
    {
        static BarPanel Bar(double fraction) => new()
        {
            Fraction = fraction,
            Width = 200,
            Height = 18,
            Children = { new Border(), new Border { Width = 20 } },
        };
        var bars = new[] { Bar(1), Bar(0.5), Bar(0.0001), Bar(0) };
        var stack = new StackPanel();
        stack.Children.AddRange(bars);
        var window = new Window { Content = stack };
        window.Show();
        try
        {
            window.UpdateLayout();
            bars.Select(bar => bar.Children[0].Bounds.Width).Should().Equal(172, 86, 2, 0);
            bars.Select(bar => bar.Children[1].Bounds.X).Should().Equal(180, 94, 10, 0);
        }
        finally { window.Close(); }
    }

    [AvaloniaFact]
    public async Task Buttons_ShouldCenterTheirLabels()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        foreach (var name in new[] { "DrawButton", "BacklogMenuButton", "DiscoverNavigation" })
        {
            var button = app.Window.FindControl<Button>(name)!;
            var label = button.GetVisualDescendants().OfType<TextBlock>().First();
            var center = label.TranslatePoint(new Point(0, label.Bounds.Height / 2), button)!.Value.Y;
            center.Should().BeApproximately(button.Bounds.Height / 2, 1.5, name);
        }
    }

    [AvaloniaFact]
    public async Task EveryPage_ShouldFitTheSmallestWindowAndNameItsControls()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        await app.Workspace.DrawAsync();
        foreach (var page in new[] { "discover", "duel", "library", "insights", "history", "settings" })
        {
            app.ViewModel.NavigateCommand.Execute(page);
            app.ViewModel.AdvancedFilters = app.ViewModel.ShowsFilters;
            Check(page);
        }
        app.ViewModel.NavigateCommand.Execute("duel");
        app.ViewModel.StartDuelCommand.Execute(null);
        Check("running duel");
        while (app.ViewModel.IsDuelRunning) app.ViewModel.ChooseDuelCommand.Execute("left");
        Check("finished duel");

        void Check(string page)
        {
            app.Settle();
            var controls = app.Window.GetVisualDescendants().OfType<Control>()
                .Where(control => control.IsEffectivelyVisible && control is TextBlock or TemplatedControl && control.FindAncestorOfType<ScrollBar>() is null).ToArray();
            controls.Where(IsCutHorizontally)
                .Select(control => $"{control.GetType().Name} {control.Name}").Should().BeEmpty($"the {page} page has no horizontal scroll bar");
            controls.Where(control => control is Button or ComboBox or TextBox or CheckBox)
                .Where(control => string.IsNullOrWhiteSpace(ControlAutomationPeer.CreatePeerForElement(control).GetName()))
                .Select(control => $"{control.GetType().Name} {control.Name}").Should().BeEmpty($"a screen reader needs a name for every control of the {page} page");
        }
    }

    private static bool IsCutHorizontally(Control control) => control.GetVisualAncestors().Where(ancestor => ancestor.ClipToBounds)
        .Any(ancestor => control.TranslatePoint(default, ancestor) is { } origin
            && (origin.X < -0.5 || origin.X + control.Bounds.Width > ancestor.Bounds.Width + 0.5));

    [AvaloniaFact]
    public async Task Settings_ShouldOfferDrawOptionsAndListTheShortcuts()
    {
        using var app = await WindowFixture.OpenAsync(SampleLibrary());
        app.Execute("SettingsNavigation");
        app.Click(app.Window.FindControl<CheckBox>("AvoidRepeatsBox")!);
        app.ViewModel.AvoidRepeats.Should().BeFalse();
        app.Click(app.Window.FindControl<CheckBox>("RevealBox")!);
        app.ViewModel.RevealAnimation.Should().BeFalse();
        app.Window.FindControl<ItemsControl>("ShortcutList")!.ItemCount.Should().Be(app.ViewModel.Shortcuts.Count);
    }

    /// <summary>The window at its minimum size, where layout problems show up first.</summary>
    private sealed class WindowFixture : IDisposable
    {
        private WindowFixture(WorkspaceFixture workspace)
        {
            Workspace = workspace;
            Window = new MainWindow(workspace.ViewModel);
            (Window.Width, Window.Height) = (Window.MinWidth, Window.MinHeight);
            Window.Show();
            Settle();
        }

        public WorkspaceFixture Workspace { get; }

        public MainWindow Window { get; }

        public MainViewModel ViewModel => Workspace.ViewModel;

        public static async Task<WindowFixture> OpenAsync(GameEntry[] games)
        {
            var app = new WindowFixture(await WorkspaceFixture.OpenAsync(games));
            // Opening the window reads the motion preference and refreshes the library.
            await WaitUntilAsync(() => !app.ViewModel.IsRefreshing);
            app.ViewModel.IsMotionAllowed = false;
            app.Settle();
            return app;
        }

        public T Page<T>(string name) where T : Control => Window.FindControl<T>(name)!;

        public void Execute(string name)
        {
            var button = Window.FindControl<Button>(name)!;
            button.Command!.Execute(button.CommandParameter);
            Settle();
        }

        public void Settle()
        {
            Dispatcher.UIThread.RunJobs();
            Window.UpdateLayout();
            Dispatcher.UIThread.RunJobs();
        }

        public void Press(Key key, PhysicalKey physicalKey, RawInputModifiers modifiers = RawInputModifiers.None)
        {
            Window.KeyPress(key, modifiers, physicalKey, null);
            Window.KeyRelease(key, modifiers, physicalKey, null);
            Settle();
        }

        public string? FocusedRow() => (Window.FocusManager!.GetFocusedElement() as ListBoxItem)?.DataContext?.ToString();

        public void Click(Control control, MouseButton button = MouseButton.Left)
        {
            control.BringIntoView();
            Settle();
            var root = TopLevel.GetTopLevel(control)!;
            var center = control.TranslatePoint(new Point(control.Bounds.Width / 2, control.Bounds.Height / 2), root)!.Value;
            root.MouseDown(center, button);
            root.MouseUp(center, button);
            Settle();
        }

        public IReadOnlyList<MenuItem> OpenMenuItems()
        {
            var layer = OverlayLayer.GetOverlayLayer(Window);
            var popups = layer?.GetVisualDescendants().OfType<MenuItem>().ToArray() ?? Array.Empty<MenuItem>();
            popups.Should().NotBeEmpty("the menu should be open");
            return popups;
        }

        public bool IsInsidePage(Control control)
        {
            var page = Window.FindControl<ScrollViewer>("DiscoverPage")!;
            var top = control.TranslatePoint(default, page)!.Value.Y;
            return top >= -0.5 && top + control.Bounds.Height <= page.Bounds.Height + 0.5;
        }

        public void Dispose()
        {
            Window.Close();
            Workspace.Dispose();
        }
    }
}
