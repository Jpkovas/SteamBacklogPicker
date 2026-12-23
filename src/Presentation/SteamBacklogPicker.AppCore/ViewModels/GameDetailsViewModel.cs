using System;
using System.Collections.Generic;
using System.Linq;
using Domain;
using SteamBacklogPicker.UI.Services.Launch;
using SteamBacklogPicker.UI.Services.Localization;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed class GameDetailsViewModel : ObservableObject
{
    private readonly ILocalizationService _localizationService;
    private readonly bool _isPlaceholder;
    private readonly Func<IReadOnlyList<GameFact>> _describe;
    private IReadOnlyList<GameFact> _facts;
    private GameLaunchOptions _launchOptions;
    private string _title;

    private GameDetailsViewModel(
        ILocalizationService localizationService,
        GameIdentifier id,
        string title,
        string? coverImagePath,
        InstallState installState,
        OwnershipType ownershipType,
        IReadOnlyList<string> tags,
        GameLaunchOptions launchOptions,
        bool isPlaceholder,
        Func<IReadOnlyList<GameFact>>? describe = null)
    {
        _localizationService = localizationService ?? throw new ArgumentNullException(nameof(localizationService));
        Id = id;
        _title = title;
        CoverImagePath = coverImagePath;
        InstallState = installState;
        OwnershipType = ownershipType;
        Tags = tags;
        _launchOptions = launchOptions ?? GameLaunchOptions.Empty;
        _isPlaceholder = isPlaceholder;
        _describe = describe ?? Array.Empty<GameFact>;
        _facts = _describe();
    }

    public static GameDetailsViewModel CreateEmpty(ILocalizationService localizationService)
    {
        ArgumentNullException.ThrowIfNull(localizationService);
        return new GameDetailsViewModel(
            localizationService,
            GameIdentifier.Unknown,
            localizationService.GetString("GameDetails_NoSelectionTitle"),
            null,
            InstallState.Unknown,
            OwnershipType.Unknown,
            Array.Empty<string>(),
            GameLaunchOptions.Empty,
            true);
    }

    public GameIdentifier Id { get; }

    public uint? SteamAppId => Id.SteamAppId;

    public Storefront Storefront => Id.Storefront;

    public bool HasStorefront => Storefront != Storefront.Unknown;

    public string StorefrontDisplayName => Storefront switch
    {
        Storefront.Steam => _localizationService.GetString("Storefront_Steam"),
        _ => _localizationService.GetString("Storefront_Unknown"),
    };

    public string StorefrontGlyph => Storefront switch
    {
        Storefront.Steam => "🟦",
        _ => string.Empty,
    };

    public string Title
    {
        get => _title;
        private set => SetProperty(ref _title, value);
    }

    public string? CoverImagePath { get; }

    public bool HasCoverImage => !string.IsNullOrWhiteSpace(CoverImagePath);

    public bool IsPlaceholder => _isPlaceholder;

    public bool ShowArtworkPlaceholder => !HasCoverImage;

    public string ArtworkPlaceholderTitle => _isPlaceholder
        ? _localizationService.GetString("GameDetails_NoSelectionTitle")
        : _localizationService.GetString("GameDetails_NoCoverTitle");

    public string ArtworkPlaceholderSubtitle => _isPlaceholder
        ? _localizationService.GetString("GameDetails_DrawPrompt")
        : _localizationService.GetString("GameDetails_NoCoverSubtitle");

    public InstallState InstallState { get; }

    public OwnershipType OwnershipType { get; }

    public IReadOnlyList<string> Tags { get; }

    /// <summary>What Steam already knows about the game. Missing data is left out instead of shown as zero.</summary>
    public IReadOnlyList<GameFact> Facts
    {
        get => _facts;
        private set => SetProperty(ref _facts, value);
    }

    public bool HasFacts => Facts.Count > 0;

    public bool CanOpenStore => _launchOptions.Store.IsSupported;

    public bool CanOpenLibrary => _launchOptions.Library.IsSupported;

    public bool CanLaunch => _launchOptions.Launch.IsSupported;

    public bool CanInstall => _launchOptions.Install.IsSupported;

    public string? LaunchUri => _launchOptions.Launch.ProtocolUri;

    public string? InstallUri => _launchOptions.Install.ProtocolUri;

    public string? LaunchErrorMessage => _launchOptions.Launch.ErrorMessage;

    public string? InstallErrorMessage => _launchOptions.Install.ErrorMessage;

    public string InstallationStatus => InstallState switch
    {
        InstallState.Installed => _localizationService.GetString("GameDetails_InstallState_Installed"),
        InstallState.Available => _localizationService.GetString("GameDetails_InstallState_Available"),
        InstallState.Unknown => _localizationService.GetString("GameDetails_InstallState_Unknown"),
        _ => _localizationService.GetString("GameDetails_InstallState_Unknown"),
    };

    public string OwnershipStatus => _localizationService.GetString(OwnershipType switch
    {
        OwnershipType.Owned => "Workspace_Owned",
        OwnershipType.FamilyShared => "Workspace_Family",
        _ => "Workspace_AccessUnknown"
    });

    public void RefreshLocalization()
    {
        if (_isPlaceholder)
        {
            Title = _localizationService.GetString("GameDetails_NoSelectionTitle");
        }

        Facts = _describe();
        OnPropertyChanged(nameof(InstallationStatus));
        OnPropertyChanged(nameof(OwnershipStatus));
        OnPropertyChanged(nameof(StorefrontDisplayName));
        OnPropertyChanged(nameof(ArtworkPlaceholderTitle));
        OnPropertyChanged(nameof(ArtworkPlaceholderSubtitle));
    }

    internal GameLaunchOptions LaunchOptions => _launchOptions;

    internal void UpdateLaunchOptions(GameLaunchOptions launchOptions)
    {
        _launchOptions = launchOptions ?? GameLaunchOptions.Empty;
        OnPropertyChanged(nameof(CanLaunch));
        OnPropertyChanged(nameof(CanInstall));
        OnPropertyChanged(nameof(CanOpenStore));
        OnPropertyChanged(nameof(CanOpenLibrary));
        OnPropertyChanged(nameof(LaunchUri));
        OnPropertyChanged(nameof(InstallUri));
        OnPropertyChanged(nameof(LaunchErrorMessage));
        OnPropertyChanged(nameof(InstallErrorMessage));
    }

    public static GameDetailsViewModel FromGame(
        GameEntry game,
        string? coverPath,
        ILocalizationService localizationService,
        GameLaunchOptions launchOptions,
        Func<IReadOnlyList<GameFact>>? describe = null)
    {
        ArgumentNullException.ThrowIfNull(game);
        ArgumentNullException.ThrowIfNull(localizationService);
        ArgumentNullException.ThrowIfNull(launchOptions);
        var tags = game.Tags?.Where(tag => !string.IsNullOrWhiteSpace(tag)).Distinct(StringComparer.OrdinalIgnoreCase).ToArray()
                   ?? Array.Empty<string>();
        return new GameDetailsViewModel(
            localizationService,
            game.Id,
            game.Title,
            coverPath,
            game.InstallState,
            game.OwnershipType,
            tags,
            launchOptions,
            false,
            describe);
    }
}
