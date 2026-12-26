using System;
using System.Collections.Generic;
using Domain;

namespace SteamClientAdapter;

public sealed record class SteamAppDefinition
{
    private IReadOnlyList<string> _collections = Array.Empty<string>();
    private IReadOnlyList<int> _storeCategoryIds = Array.Empty<int>();
    private IReadOnlyList<SteamPlatform> _supportedPlatforms = Array.Empty<SteamPlatform>();
    private GameMetadata _metadata = GameMetadata.Empty;

    public SteamAppDefinition(uint AppId, string? Name, bool IsInstalled, string? Type, IReadOnlyList<string>? Collections)
    {
        this.AppId = AppId;
        this.Name = Name;
        this.IsInstalled = IsInstalled;
        this.Type = Type;
        this.Collections = Collections ?? Array.Empty<string>();
    }

    public uint AppId { get; init; }

    public string? Name { get; init; }

    // Historical profile flag retained for compatibility; it is not installation evidence.
    public bool IsInstalled { get; init; }

    public InstallState InstallState { get; init; } = InstallState.Unknown;

    public OwnershipType OwnershipType { get; init; } = OwnershipType.Unknown;

    public string? Type { get; init; }

    public IReadOnlyList<string> Collections
    {
        get => _collections;
        init => _collections = value ?? Array.Empty<string>();
    }

    public IReadOnlyList<int> StoreCategoryIds
    {
        get => _storeCategoryIds;
        init => _storeCategoryIds = value ?? Array.Empty<int>();
    }

    public SteamDeckCompatibility DeckCompatibility { get; init; } = SteamDeckCompatibility.Unknown;

    public IReadOnlyList<SteamPlatform> SupportedPlatforms
    {
        get => _supportedPlatforms;
        init => _supportedPlatforms = value ?? Array.Empty<SteamPlatform>();
    }

    public GameMetadata Metadata
    {
        get => _metadata;
        init => _metadata = value ?? GameMetadata.Empty;
    }

    /// <summary>Lifetime playtime of the current account. Null means that Steam has no activity data at all.</summary>
    public TimeSpan? Playtime { get; init; }

    public TimeSpan? RecentPlaytime { get; init; }

    public DateTimeOffset? LastPlayed { get; init; }

    public AchievementProgress? Achievements { get; init; }
}
