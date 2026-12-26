using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Domain;
using Domain.Selection;
using FluentAssertions;
using SteamBacklogPicker.UI.Services.Library;
using SteamBacklogPicker.UI.ViewModels;
using SteamCatalog;
using SteamClientAdapter;
using SteamKit2.Internal;
using Xunit;
using WorkspaceTestUtilities;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

/// <summary>The other half is LibraryRuleTests.swift.</summary>
public sealed class LibraryRuleTests
{
    private const ulong Me = 76561198000000001;
    private const ulong Relative = 76561198000000002;
    private static readonly LibraryRules Shared = SharedCases.Load<LibraryRules>("library-rules.json");

    [Fact]
    public async Task Queries_ShouldMatchTheSharedCases()
    {
        Shared.Queries.Should().NotBeEmpty();
        foreach (var queries in Shared.Queries.GroupBy(query => query.Language))
        {
            using var fixture = new WorkspaceFixture(Shared.Games.Select(game => game.ToGame(Shared.Now)).ToArray(), queries.Key, null);
            foreach (var game in Shared.Games) fixture.Backlog.SetStatus("local", game.Id, game.Status);
            await fixture.ViewModel.InitializeAsync();
            foreach (var query in queries)
            {
                query.Apply(fixture.ViewModel);

                fixture.ViewModel.VisibleGames.Select(card => card.AppId!.Value).Should().Equal(query.Games, query.ToString());
            }
        }
    }

    [Fact]
    public void Suggestions_ShouldMatchTheSharedCases()
    {
        Shared.Suggestions.Should().NotBeEmpty();
        foreach (var day in Shared.Suggestions)
        {
            var candidates = Shared.Games.Select(game => new DrawCandidate(
                game.ToGame(Shared.Now), game.Status == BacklogStatus.WantToPlay, game.Status == BacklogStatus.Playing));

            var picks = DailyPicks.Choose(candidates, day.Now.ToOffset(TimeSpan.FromHours(day.UtcOffsetHours)), Shared.Games.Length);

            picks.Select(pick => pick.Game.SteamAppId!.Value).Should().Equal(day.Games, day.ToString());
        }
    }

    [Fact]
    public async Task FamilyLibraries_ShouldMatchTheSharedCases()
    {
        Shared.Families.Should().NotBeEmpty();
        foreach (var expected in Shared.Families)
        {
            var directory = Path.Combine(Path.GetTempPath(), "sbp-family-" + Guid.NewGuid().ToString("N"));
            try
            {
                var local = new WorkspaceFixture.FakeLibrary { Games = expected.Library.Select(game => game.ToGame(Shared.Now)).ToArray() };
                var family = new FamilyStub(expected.Answered()) { CurrentIdentity = new SteamSessionIdentity(Me, "me") };
                var profile = new Profile(expected.AnotherProfile ? Relative : Me);
                using var service = new CatalogLibraryService(local, profile, new CatalogStub(), family, directory);

                var library = await service.SynchronizeAsync();

                library.Select(SharedResult.Of).Should().Equal(expected.Result, expected.Why);
            }
            finally
            {
                if (Directory.Exists(directory)) Directory.Delete(directory, recursive: true);
            }
        }
    }

    private sealed class Profile(ulong account) : ISteamVdfFallback
    {
        public string? GetCurrentUserSteamId() => account.ToString();
        public IReadOnlyCollection<uint> GetInstalledAppIds() => [];
        public bool IsSubscribedFromFamilySharing(uint appId) => false;
        public IReadOnlyDictionary<uint, SteamAppDefinition> GetKnownApps() => new Dictionary<uint, SteamAppDefinition>();
        public IReadOnlyList<SteamCollectionDefinition> GetCollections() => [];
    }

    private sealed record LibraryRules(DateTimeOffset Now, SharedFacts[] Games, SharedQuery[] Queries, SharedDay[] Suggestions, SharedFamily[] Families);

    private sealed record SharedDay(DateTimeOffset Now, double UtcOffsetHours, uint[] Games);

    private sealed record SharedQuery(
        uint[] Games,
        string? Why = null,
        string Language = "en-US",
        string Search = "",
        string Owner = "All",
        string Status = "Active",
        LibrarySort Sort = LibrarySort.Title,
        SharedFilters? Filters = null)
    {
        public void Apply(MainViewModel workspace)
        {
            workspace.Preferences.ReplaceFilters((Filters ?? new SharedFilters()).ToFilters());
            workspace.SearchText = Search;
            workspace.OwnershipFilter = Owner.ToLowerInvariant();
            workspace.BacklogFilter = Status == nameof(BacklogStatus.WantToPlay) ? "want" : Status.ToLowerInvariant();
            workspace.SortChoices.Selected = workspace.SortChoices.Options.Single(option => option.Value == Sort);
        }
    }

    private sealed record SharedFilters(
        bool Installed = false,
        bool Deck = false,
        bool Mac = false,
        string? Collection = null,
        ProductCategory[]? Categories = null,
        PlaytimeBand? Playtime = null,
        PlayerMode Players = PlayerMode.Any,
        int? Genre = null,
        int? Tag = null,
        int? Reviews = null,
        string? GameLanguage = null,
        bool Controller = false)
    {
        public SelectionFilters ToFilters()
        {
            var filters = new SelectionFilters
            {
                RequireInstalled = Installed,
                ExcludeDeckUnsupported = Deck,
                RequireMacCompatible = Mac,
                RequiredCollection = Collection,
                Playtime = Playtime,
                Players = Players,
                RequiredGenreId = Genre,
                RequiredTagId = Tag,
                MinimumReviewPercentage = Reviews,
                RequiredLanguage = GameLanguage,
                RequireControllerSupport = Controller,
            };
            if (Categories is not null) filters.IncludedCategories = Categories.ToList();
            return filters;
        }
    }

    private sealed record SharedFamily(
        string Why, SharedFacts[] Library, SharedApp[] Answer, SharedResult[] Result,
        bool Outdated = false, bool WithoutFamily = false, bool AnotherProfile = false)
    {
        /// <summary>What the client of Steam makes of the answer.</summary>
        public FamilySnapshot Answered()
        {
            if (WithoutFamily) return new FamilySnapshot { Status = FamilySnapshotStatus.Success };
            var response = new CFamilyGroups_GetSharedLibraryApps_Response();
            response.apps.AddRange(Answer.Select(app => app.ToProtocol()));
            var snapshot = SteamKitCatalogTransport.MapFamilyApps(Me, "english", 1, response);
            return Outdated ? snapshot with { IsStale = true, IsFromCache = true } : snapshot;
        }
    }

    private sealed record SharedApp(uint Id, string Name, int Type, string[] Owners, int Excluded = 0)
    {
        public CFamilyGroups_GetSharedLibraryApps_Response.SharedApp ToProtocol()
        {
            var app = new CFamilyGroups_GetSharedLibraryApps_Response.SharedApp
            {
                appid = Id, name = Name, app_type = (EProtoAppType)Type, exclude_reason = (ESharedLibraryExcludeReason)Excluded,
            };
            app.owner_steamids.AddRange(Owners.Select(owner => owner == "me" ? Me : Relative));
            return app;
        }
    }

    private sealed record SharedResult(uint Id, string Title, OwnershipType Owner, ProductCategory Category, bool Installed = false, int? Minutes = null)
    {
        public static SharedResult Of(GameEntry game) => new(
            game.SteamAppId!.Value, game.Title, game.OwnershipType, game.ProductCategory,
            game.InstallState == InstallState.Installed, (int?)game.Playtime?.TotalMinutes);
    }
}
