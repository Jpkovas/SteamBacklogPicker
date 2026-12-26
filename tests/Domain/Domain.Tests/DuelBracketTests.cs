using System;
using System.Collections.Generic;
using System.Linq;
using Domain;
using Domain.Duel;
using FluentAssertions;
using Xunit;

namespace Domain.Tests;

public sealed class DuelBracketTests
{
    [Theory]
    [InlineData(0, 0)]
    [InlineData(1, 0)]
    [InlineData(2, 2)]
    [InlineData(3, 2)]
    [InlineData(7, 4)]
    [InlineData(500, 8)]
    public void SizeFor_ShouldUseTheLargestPossibleBracket(int available, int expected)
        => DuelBracket.SizeFor(available).Should().Be(expected);

    [Fact]
    public void Choose_ShouldAdvanceWinnersUntilAChampionRemains()
    {
        var bracket = DuelBracket.Create(Games(8));
        var rounds = new List<(int Round, int Match, int Contenders)>();

        while (!bracket.IsFinished)
        {
            rounds.Add((bracket.Round, bracket.Match, bracket.ContendersInRound));
            bracket = bracket.Choose(DuelSide.Right);
        }

        rounds.Should().Equal((1, 1, 8), (1, 2, 8), (1, 3, 8), (1, 4, 8), (2, 1, 4), (2, 2, 4), (3, 1, 2));
        bracket.DecidedMatches.Should().Be(bracket.TotalMatches).And.Be(7);
        bracket.Champion!.SteamAppId.Should().Be(8u);
        bracket.Left.Should().BeNull();
        bracket.Invoking(finished => finished.Choose(DuelSide.Left)).Should().Throw<InvalidOperationException>();
    }

    [Fact]
    public void Choose_ShouldNotChangeThePreviousBracket()
    {
        var first = DuelBracket.Create(Games(4));

        var second = first.Choose(DuelSide.Left);

        first.Left!.SteamAppId.Should().Be(1u);
        first.DecidedMatches.Should().Be(0);
        second.Left!.SteamAppId.Should().Be(3u);
        second.Right!.SteamAppId.Should().Be(4u);
    }

    [Fact]
    public void Create_ShouldRejectInvalidBrackets()
    {
        FluentActions.Invoking(() => DuelBracket.Create(Games(3))).Should().Throw<ArgumentException>();
        FluentActions.Invoking(() => DuelBracket.Create(Games(1).Concat(Games(1)))).Should().Throw<ArgumentException>();
    }

    private static GameEntry[] Games(int count) => Enumerable.Range(1, count)
        .Select(id => new GameEntry { Id = GameIdentifier.ForSteam((uint)id), Title = $"Game {id}" }).ToArray();
}
