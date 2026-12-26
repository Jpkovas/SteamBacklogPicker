using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class GameLabelTests
{
    [Theory]
    [InlineData(InstallState.Installed, OwnershipType.Owned, "Installed on this computer · From your owned library")]
    [InlineData(InstallState.Installed, OwnershipType.FamilyShared, "Installed on this computer · Family access · availability to be confirmed by Steam")]
    [InlineData(InstallState.Available, OwnershipType.FamilyShared, "Family access · availability to be confirmed by Steam")]
    [InlineData(InstallState.Available, OwnershipType.Unknown, "Found in your local Steam files")]
    public async Task SelectionReason_ShouldTellWhereTheGameIsAndWhereItComesFrom(InstallState state, OwnershipType ownership, string expected)
    {
        using var fixture = await OpenAsync(Game(1, "Alder", state: state) with { OwnershipType = ownership });

        fixture.ViewModel.SelectionReason.Should().Be(expected);
    }

    [Fact]
    public async Task SelectionReason_ShouldBeEmptyWithoutAGame()
    {
        using var fixture = await OpenAsync();

        fixture.ViewModel.SelectionReason.Should().BeEmpty();
    }

    [Fact]
    public async Task BacklogLabel_ShouldInviteToClassifyUntilTheGameHasAStatus()
    {
        using var fixture = await OpenAsync(Game(1, "Alder"));
        fixture.Card(1).HasStatus.Should().BeFalse();
        fixture.Card(1).BacklogLabel.Should().Be("Set status");

        fixture.ViewModel.SetBacklogStatus(fixture.Card(1), BacklogStatus.Playing);

        fixture.Card(1).HasStatus.Should().BeTrue();
        fixture.Card(1).BacklogLabel.Should().Be("Playing");
        fixture.ViewModel.StatusChoices.Select(choice => choice.Label).Should().Contain("Unsorted", "a menu needs a name for having no status");
    }

    [Theory]
    [InlineData("en-US")]
    [InlineData("pt-BR")]
    public async Task HistoryTime_ShouldFollowTheLanguageOfTheInterface(string language)
    {
        using var fixture = await OpenAsync(Game(1, "Alder"));
        await fixture.DrawAsync();

        await fixture.ChangeLanguageAsync(language);

        fixture.ViewModel.History.Should().ContainSingle()
            .Which.Time.Should().Be(fixture.Backlog.GetHistory("local")[0].SelectedAt.LocalDateTime.ToString("g", CultureInfo.GetCultureInfo(language)));
    }
}
