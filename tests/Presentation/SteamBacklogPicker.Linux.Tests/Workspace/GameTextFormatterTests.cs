using System;
using System.Linq;
using System.Text.RegularExpressions;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Store;
using Xunit;
using WorkspaceTestUtilities;
using static WorkspaceTestUtilities.WorkspaceFixture;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

public sealed class GameTextFormatterTests
{
    [Theory]
    [InlineData(0, "0 min", "0 min")]
    [InlineData(45, "45 min", "45 min")]
    [InlineData(60, "1 h", "1 h")]
    [InlineData(210, "3,5 h", "3.5 h")]
    [InlineData(1250, "21 h", "21 h")]
    [InlineData(74_040, "1.234 h", "1,234 h")]
    public void Playtime_ShouldFollowTheLanguage(int minutes, string portuguese, string english)
    {
        Formatter("pt-BR").Playtime(TimeSpan.FromMinutes(minutes)).Should().Be(portuguese);
        Formatter("en-US").Playtime(TimeSpan.FromMinutes(minutes)).Should().Be(english);
    }

    [Theory]
    [InlineData(0, "hoje")]
    [InlineData(1, "ontem")]
    [InlineData(5, "há 5 dias")]
    [InlineData(59, "há 59 dias")]
    [InlineData(60, "há 2 meses")]
    [InlineData(90, "há 3 meses")]
    [InlineData(730, "há 24 meses")]
    [InlineData(731, "há 2 anos")]
    public void Ago_ShouldUseTheLargestSensibleUnit(int days, string expected)
        => Formatter("pt-BR").Ago(Now.AddDays(-days), Now).Should().Be(expected);

    [Fact]
    public void Ago_ShouldCompareCalendarDaysInTheLocalTimeZone()
    {
        var earlyMorning = new DateTimeOffset(2026, 12, 20, 1, 0, 0, TimeSpan.FromHours(-3));
        var lateNight = new DateTimeOffset(2026, 12, 20, 2, 30, 0, TimeSpan.Zero);

        Formatter("en-US").Ago(lateNight, earlyMorning).Should().Be("yesterday", "23:30 local time belongs to the previous day");
        Formatter("en-US").Ago(earlyMorning.AddHours(5), earlyMorning).Should().Be("today", "a fast clock must not produce a negative span");
    }

    [Theory]
    [InlineData(0, "0%")]
    [InlineData(0.004, "<1%")]
    [InlineData(0.5, "50%")]
    [InlineData(0.996, "99%")]
    [InlineData(1, "100%")]
    public void Percentage_ShouldNotRoundToNothingOrToEverything(double ratio, string expected)
        => Formatter("en-US").Percentage(ratio).Should().Be(expected);

    [Theory]
    [InlineData(0.0001, "<0.1%", "<0,1%")]
    [InlineData(0.0042, "0.4%", "0,4%")]
    [InlineData(0.25, "25%", "25%")]
    public void Odds_ShouldKeepSmallChancesReadable(double chance, string english, string portuguese)
    {
        Formatter("en-US").Odds(chance).Should().Be(english);
        Formatter("pt-BR").Odds(chance).Should().Be(portuguese);
    }

    [Theory]
    [InlineData(700L * 1024 * 1024, "700\u00A0MB")]
    [InlineData(1536L * 1024 * 1024, "1,5\u00A0GB")]
    [InlineData(1536L * 1024 * 1024 * 1024, "1.536\u00A0GB")]
    public void Size_ShouldPreferGigabytes(long bytes, string expected)
        => Formatter("pt-BR").Size(bytes).Should().Be(expected);

    [Fact]
    public void Reason_ShouldHaveWordsForEveryKind()
    {
        foreach (var language in new[] { "pt-BR", "en-US" })
        {
            var formatter = Formatter(language);
            foreach (var kind in Enum.GetValues<DrawReasonKind>())
            {
                var text = formatter.Reason(new DrawReason(kind, 96, TimeSpan.FromDays(800)), Game(1, "Game", idleDays: 3), Now);
                text.Should().NotContain("Reason_").And.NotContain("{");
            }
        }

        Formatter("pt-BR").Reason(new DrawReason(DrawReasonKind.LongUntouched, Duration: TimeSpan.FromDays(800)), Game(1, "Game"), Now)
            .Should().Be("Parado há 2 anos");
        Formatter("pt-BR").Reason(new DrawReason(DrawReasonKind.Acclaimed), Game(1, "Game"), Now)
            .Should().Be("Aclamado pelos jogadores", "without a percentage there is nothing to quote");
    }

    [Fact]
    public void Activity_ShouldSkipWhatIsUnknown()
    {
        var formatter = Formatter("pt-BR");

        formatter.Activity(Game(1, "Unknown"), Now).Should().BeEmpty();
        formatter.Activity(Game(1, "New", minutes: 0, reviews: 91), Now).Should().Be("Nunca aberto · 91% positivas");
        formatter.Activity(Game(1, "Old", minutes: 90, idleDays: 5), Now).Should().Be("1,5 h · há 5 dias");
    }

    [Fact]
    public void Translations_ShouldAgreeBetweenLanguages()
    {
        var localization = new LocalizationService();
        localization.SetLanguage("pt-BR");
        var portuguese = localization.GetAllStrings();
        localization.SetLanguage("en-US");
        var english = localization.GetAllStrings();

        portuguese.Keys.Should().BeEquivalentTo(english.Keys);
        foreach (var (key, text) in portuguese)
        {
            Placeholders(text).Should().Equal(Placeholders(english[key]), $"'{key}' receives the same values in both languages");
            text.Should().NotBeNullOrWhiteSpace();
        }
    }

    private static string[] Placeholders(string text) => Regex.Matches(text, @"\{\d+\}").Select(match => match.Value).Distinct().Order().ToArray();

    private static GameTextFormatter Formatter(string language)
    {
        var localization = new LocalizationService();
        localization.SetLanguage(language);
        return new GameTextFormatter(localization, StoreVocabulary.Default);
    }
}
