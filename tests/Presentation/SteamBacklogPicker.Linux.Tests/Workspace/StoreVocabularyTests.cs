using System;
using System.IO;
using System.Linq;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Store;
using Xunit;
using WorkspaceTestUtilities;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class StoreVocabularyTests
{
    [Theory]
    [InlineData(1, "Action", "Ação")]
    [InlineData(28, "Simulation", "Simulação")]
    public void GenreName_ShouldFollowTheLanguage(int id, string english, string portuguese)
    {
        StoreVocabulary.Default.GenreName(id, "en-US").Should().Be(english);
        StoreVocabulary.Default.GenreName(id, "pt-BR").Should().Be(portuguese);
    }

    [Fact]
    public void Default_ShouldHaveEveryNameInBothLanguages()
    {
        var vocabulary = StoreVocabulary.Default;

        vocabulary.GenreIds.Should().HaveCountGreaterThan(10);
        vocabulary.TagIds.Should().HaveCountGreaterThan(400);
        foreach (var language in new[] { "en-US", "pt-BR" })
        {
            vocabulary.GenreIds.Select(id => vocabulary.GenreName(id, language)).Should().OnlyHaveUniqueItems().And.NotContain(name => string.IsNullOrWhiteSpace(name));
            vocabulary.TagIds.Select(id => vocabulary.TagName(id, language)).Should().NotContain(name => string.IsNullOrWhiteSpace(name) || name != name.Trim());
        }
    }

    [Fact]
    public void Default_ShouldNameTheTagsUsedByQuickSessions()
    {
        // The planner only knows numbers. A wrong one would silently change which games count as quick.
        StoreVocabulary.Default.TagName(1716, "en").Should().Be("Roguelike");
        StoreVocabulary.Default.TagName(1664, "en").Should().Be("Puzzle");
        StoreVocabulary.Default.TagName(122, "en").Should().Be("RPG");
        StoreVocabulary.Default.TagName(1695, "en").Should().Be("Open World");
        DrawPlanner.FitsQuickSession(WorkspaceFixture.Game(1, "Rogue", tags: new[] { 1716 })).Should().BeTrue();
    }

    [Fact]
    public void GenreName_ShouldAdmitThatAnIdentifierIsUnknown()
    {
        StoreVocabulary.Default.GenreName(123456789, "en").Should().BeNull();
        StoreVocabulary.Default.TagName(1, "en").Should().BeNull();
    }

    [Theory]
    [InlineData("genre\t1\tAction")]
    [InlineData("genre\tone\tAction\tAção")]
    [InlineData("mood\t1\tAction\tAção")]
    public void Parse_ShouldRejectMalformedLines(string line)
        => FluentActions.Invoking(() => StoreVocabulary.Parse(new StringReader(line))).Should().Throw<FormatException>();
}
