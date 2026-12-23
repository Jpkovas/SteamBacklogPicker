using System.Collections.Generic;
using System.Linq;
using Domain;

namespace Domain.Selection;

public sealed class SelectionFilters
{
    public bool RequireInstalled { get; set; }

    public bool ExcludeDeckUnsupported { get; set; }

    public bool RequireMacCompatible { get; set; }

    public string? RequiredCollection { get; set; }

    public List<ProductCategory> IncludedCategories { get; set; } = new() { ProductCategory.Game };

    public bool FilterByStorefront { get; set; }

    public List<Storefront>? IncludedStorefronts { get; set; }

    /// <summary>Keeps only games in this playtime range. Null accepts everything, including unknown playtime.</summary>
    public PlaytimeBand? Playtime { get; set; }

    public PlayerMode Players { get; set; }

    /// <summary>Steam genre identifier.</summary>
    public int? RequiredGenreId { get; set; }

    /// <summary>Steam community tag identifier.</summary>
    public int? RequiredTagId { get; set; }

    /// <summary>Minimum share of positive reviews, from 1 to 100.</summary>
    public int? MinimumReviewPercentage { get; set; }

    /// <summary>Steam language code that the game must support, such as "brazilian".</summary>
    public string? RequiredLanguage { get; set; }

    public bool RequireControllerSupport { get; set; }

    public SelectionFilters Clone()
    {
        return new SelectionFilters
        {
            RequireInstalled = RequireInstalled,
            ExcludeDeckUnsupported = ExcludeDeckUnsupported,
            RequireMacCompatible = RequireMacCompatible,
            RequiredCollection = RequiredCollection,
            IncludedCategories = IncludedCategories is null ? new List<ProductCategory>() : new List<ProductCategory>(IncludedCategories),
            FilterByStorefront = FilterByStorefront,
            IncludedStorefronts = IncludedStorefronts is null ? null : new List<Storefront>(IncludedStorefronts),
            Playtime = Playtime,
            Players = Players,
            RequiredGenreId = RequiredGenreId,
            RequiredTagId = RequiredTagId,
            MinimumReviewPercentage = MinimumReviewPercentage,
            RequiredLanguage = RequiredLanguage,
            RequireControllerSupport = RequireControllerSupport,
        };
    }

    internal void Normalize()
    {
        RequiredCollection = string.IsNullOrWhiteSpace(RequiredCollection)
            ? null
            : RequiredCollection.Trim();
        if (IncludedCategories is null)
        {
            IncludedCategories = new List<ProductCategory> { ProductCategory.Game };
        }
        else
        {
            IncludedCategories = IncludedCategories
                .Select(NormalizeCategory)
                .Distinct()
                .ToList();
        }

        if (IncludedStorefronts is not null)
        {
            IncludedStorefronts = IncludedStorefronts
                .Where(store => store != Storefront.Unknown)
                .Distinct()
                .ToList();
        }

        // Settings files are editable by hand; an impossible value must not empty the library.
        if (Playtime is { } playtime && !Enum.IsDefined(playtime)) Playtime = null;
        if (!Enum.IsDefined(Players)) Players = PlayerMode.Any;
        if (RequiredGenreId <= 0) RequiredGenreId = null;
        if (RequiredTagId <= 0) RequiredTagId = null;
        if (MinimumReviewPercentage is <= 0 or > 100) MinimumReviewPercentage = null;
        RequiredLanguage = string.IsNullOrWhiteSpace(RequiredLanguage) ? null : RequiredLanguage.Trim().ToLowerInvariant();
    }

    /// <summary>Checks the store and activity filters. Missing data never satisfies an active filter.</summary>
    internal bool MatchesStoreData(GameEntry game)
    {
        if (Playtime is { } playtime && PlaytimeBands.Of(game) != playtime) return false;
        if (!PlayerModes.Supports(game, Players)) return false;
        var metadata = game.Metadata;
        if (RequiredGenreId is { } genre && !metadata.GenreIds.Contains(genre)) return false;
        if (RequiredTagId is { } tag && !metadata.StoreTagIds.Contains(tag)) return false;
        if (MinimumReviewPercentage is { } minimum && !(metadata.ReviewPercentage >= minimum)) return false;
        if (RequiredLanguage is { } language && !metadata.Languages.Contains(language, StringComparer.OrdinalIgnoreCase)) return false;
        return !RequireControllerSupport || metadata.ControllerSupport != ControllerSupport.Unknown;
    }

    internal static ProductCategory NormalizeCategory(ProductCategory category)
    {
        return category switch
        {
            ProductCategory.Unknown => ProductCategory.Game,
            ProductCategory.DLC => ProductCategory.Other,
            _ => category,
        };
    }
}
