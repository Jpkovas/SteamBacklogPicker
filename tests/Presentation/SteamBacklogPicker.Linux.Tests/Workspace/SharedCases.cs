using System;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;
using Domain;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.Linux.Tests.Workspace;

/// <summary>Cases that this app and the macOS one read, so a rule cannot change on one side only.</summary>
internal static class SharedCases
{
    private static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    public static T Load<T>(string file)
        => JsonSerializer.Deserialize<T>(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SharedCases", file)), Options)!;
}

/// <summary>A game in the words of the shared cases.</summary>
internal sealed record SharedFacts(
    string Title,
    uint Id = 1,
    OwnershipType Owner = OwnershipType.Owned,
    BacklogStatus Status = BacklogStatus.None,
    int? Minutes = null,
    int? RecentMinutes = null,
    double? IdleDays = null,
    bool Installed = false,
    long? Size = null,
    ProductCategory Category = ProductCategory.Game,
    string[]? Collections = null,
    int[]? Players = null,
    SteamDeckCompatibility Deck = SteamDeckCompatibility.Unknown,
    SteamPlatform[]? Platforms = null,
    int[]? Genres = null,
    int[]? Tags = null,
    int? Reviews = null,
    int? ReviewScore = null,
    int? Metacritic = null,
    DateTimeOffset? Released = null,
    string[]? Languages = null,
    ControllerSupport Controller = ControllerSupport.Unknown,
    string? Developer = null)
{
    public GameEntry ToGame(DateTimeOffset now) => new()
    {
        Id = GameIdentifier.ForSteam(Id),
        Title = Title,
        OwnershipType = Owner,
        InstallState = Installed ? InstallState.Installed : InstallState.Available,
        ProductCategory = Category,
        SizeOnDisk = Size,
        Playtime = Minutes is { } played ? TimeSpan.FromMinutes(played) : null,
        RecentPlaytime = RecentMinutes is { } recent ? TimeSpan.FromMinutes(recent) : null,
        LastPlayed = IdleDays is { } days ? now.AddDays(-days) : null,
        Tags = Collections ?? Array.Empty<string>(),
        StoreCategoryIds = Players ?? Array.Empty<int>(),
        DeckCompatibility = Deck,
        SupportedPlatforms = Platforms ?? Array.Empty<SteamPlatform>(),
        Metadata = new GameMetadata
        {
            GenreIds = Genres ?? Array.Empty<int>(),
            StoreTagIds = Tags ?? Array.Empty<int>(),
            ReviewPercentage = Reviews,
            ReviewScore = ReviewScore,
            MetacriticScore = Metacritic,
            ReleaseDate = Released,
            Languages = Languages ?? Array.Empty<string>(),
            ControllerSupport = Controller,
            Developer = Developer,
        },
    };
}
