using System.Linq;
using System.Threading.Tasks;
using FluentAssertions;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class ShortcutTests
{
    [Theory]
    [InlineData("D1", "Discover")]
    [InlineData("D2", "Duel")]
    [InlineData("D3", "Library")]
    [InlineData("NumPad4", "Insights")]
    [InlineData("NumPad5", "History")]
    [InlineData("D6", "Settings")]
    public async Task RunShortcut_ShouldOpenPagesInMenuOrder(string key, string title)
    {
        using var fixture = await OpenAsync(Game(1, "One"));

        fixture.ViewModel.RunShortcut(key, control: false).Should().BeFalse("plain digits belong to whoever has the focus");
        fixture.ViewModel.RunShortcut(key, control: true).Should().BeTrue();

        fixture.ViewModel.PageTitle.Should().Be(title);
    }

    [Theory]
    [InlineData("D7")]
    [InlineData("D0")]
    [InlineData("NumPad9")]
    [InlineData("Delete")]
    [InlineData("Down")]
    [InlineData("Divide")]
    [InlineData("A")]
    public async Task RunShortcut_ShouldLeaveOtherKeysAlone(string key)
    {
        using var fixture = await OpenAsync(Game(1, "One"));

        fixture.ViewModel.RunShortcut(key, control: true).Should().BeFalse();
        fixture.ViewModel.RunShortcut(key, control: false).Should().BeFalse();

        fixture.ViewModel.IsDiscoverPage.Should().BeTrue();
    }

    [Fact]
    public async Task RunShortcut_ShouldDrawFromAnyPage()
    {
        using var fixture = await OpenAsync(Game(1, "Only game", minutes: 10));
        fixture.ViewModel.NavigateCommand.Execute("history");

        fixture.ViewModel.RunShortcut("D", control: true).Should().BeTrue();
        await WaitUntilAsync(() => !fixture.ViewModel.IsDrawing);

        fixture.ViewModel.IsDiscoverPage.Should().BeTrue();
        fixture.ViewModel.HasDrawSummary.Should().BeTrue();
    }

    [Fact]
    public async Task RunShortcut_ShouldPlayAWholeDuel()
    {
        using var fixture = await OpenAsync(Enumerable.Range(1, 4).Select(id => Game((uint)id, "Game " + id)).ToArray());
        var vm = fixture.ViewModel;
        vm.StartDuelCommand.Execute(null);
        vm.RunShortcut("Left", control: false).Should().BeFalse("arrows only choose while the duel is on screen");

        vm.NavigateCommand.Execute("duel");
        var opening = vm.DuelProgress;
        vm.RunShortcut("Left", control: false).Should().BeTrue();
        vm.DuelProgress.Should().NotBe(opening);
        vm.RunShortcut("Back", control: false).Should().BeTrue();
        vm.DuelProgress.Should().Be(opening);
        vm.RunShortcut("Right", control: false);
        vm.RunShortcut("Z", control: true).Should().BeTrue();
        vm.DuelProgress.Should().Be(opening);

        for (var match = 0; match < 3; match++) vm.RunShortcut("Right", control: false);
        vm.IsDuelFinished.Should().BeTrue();
        vm.RunShortcut("Right", control: false).Should().BeFalse();
    }

    [Fact]
    public async Task Shortcuts_ShouldFollowTheLanguage()
    {
        using var fixture = await OpenAsync(Game(1, "One"));
        fixture.ViewModel.Shortcuts.Should().Contain(hint => hint.Keys == "Ctrl + 1 to 6");

        await fixture.ChangeLanguageAsync("pt-BR");

        fixture.ViewModel.Shortcuts.Should().Contain(hint => hint.Keys == "Ctrl + 1 a 6").And.OnlyContain(hint => hint.Description.Length > 0);
    }
}
