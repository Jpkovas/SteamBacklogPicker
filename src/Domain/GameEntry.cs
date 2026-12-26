using System.Text.Json.Serialization;

namespace Domain;

public enum OwnershipType
{
    Unknown = 0,
    Owned = 1,
    FamilyShared = 2,
}

public enum InstallState
{
    Unknown = 0,
    Installed = 1,
    Available = 2,
    [Obsolete("Sharing describes ownership. Use Installed, Available or Unknown for installation.")]
    Shared = 3,
}

public enum ProductCategory
{
    Unknown = 0,
    Game = 1,
    Soundtrack = 2,
    Software = 3,
    Tool = 4,
    Video = 5,
    DLC = 6,
    Other = 7,
}

public sealed record class GameEntry
{
    private readonly GameMetadata _metadata = GameMetadata.Empty;

    public GameIdentifier Id { get; init; } = GameIdentifier.Unknown;

    public uint? SteamAppId => Id.SteamAppId;

    public string Title { get; init; } = string.Empty;

    public OwnershipType OwnershipType { get; init; } = OwnershipType.Unknown;

    public InstallState InstallState { get; init; } = InstallState.Unknown;

    public ProductCategory ProductCategory { get; init; } = ProductCategory.Game;

    public long? SizeOnDisk { get; init; }

    /// <summary>Last session. Null when Steam has no date for it, even if the game was played.</summary>
    public DateTimeOffset? LastPlayed { get; init; }

    /// <summary>Lifetime playtime. Null means "no record", while zero means "never opened".</summary>
    public TimeSpan? Playtime { get; init; }

    /// <summary>Playtime in Steam's rolling two-week window.</summary>
    public TimeSpan? RecentPlaytime { get; init; }

    public AchievementProgress? Achievements { get; init; }

    [JsonIgnore]
    public PlayState PlayState => LastPlayed is not null || Playtime > TimeSpan.Zero
        ? PlayState.Played
        : Playtime is null ? PlayState.Unknown : PlayState.NeverPlayed;

    public IReadOnlyCollection<string> Tags { get; init; } = Array.Empty<string>();

    public IReadOnlyCollection<int> StoreCategoryIds { get; init; } = Array.Empty<int>();

    public SteamDeckCompatibility DeckCompatibility { get; init; } = SteamDeckCompatibility.Unknown;

    public IReadOnlyCollection<SteamPlatform> SupportedPlatforms { get; init; } = Array.Empty<SteamPlatform>();

    public GameMetadata Metadata
    {
        get => _metadata;
        init => _metadata = value ?? GameMetadata.Empty;
    }
}
