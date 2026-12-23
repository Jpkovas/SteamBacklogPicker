using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using Domain;
using Domain.Selection;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.ViewModels;

public sealed class SelectionPreferencesViewModel : ObservableObject, IDisposable
{
    private const int TagOptionLimit = 80;
    private static readonly int[] ReviewSteps = { 70, 80, 90, 95 };

    private readonly ISelectionEngine _selectionEngine;
    private readonly ILocalizationService _localizationService;
    private readonly GameTextFormatter _text;
    private IReadOnlyDictionary<StoreTerm, int> _termCounts = new Dictionary<StoreTerm, int>();
    private DrawMode _drawMode;
    private bool _requireInterfaceLanguage;
    private bool _requireControllerSupport;
    private bool _requireInstalled;
    private bool _excludeDeckUnsupported;
    private bool _requireMacCompatible;
    private bool _includeGames = true;
    private bool _includeSoundtracks;
    private bool _includeSoftware;
    private bool _includeTools;
    private bool _includeVideos;
    private bool _includeOther;
    private bool _includeSteam = true;
    private bool _isHydrating;
    private readonly SnapshotCollection<string> _collectionOptions = new();
    private string _noCollectionOption = string.Empty;
    private string _selectedCollection = string.Empty;
    private string? _lastSaveError;

    public SelectionPreferencesViewModel(
        ISelectionEngine selectionEngine,
        ILocalizationService localizationService,
        StoreVocabulary? vocabulary = null)
    {
        _selectionEngine = selectionEngine ?? throw new ArgumentNullException(nameof(selectionEngine));
        _localizationService = localizationService ?? throw new ArgumentNullException(nameof(localizationService));
        _text = new GameTextFormatter(localizationService, vocabulary ?? StoreVocabulary.Default);
        _localizationService.LanguageChanged += OnLanguageChanged;

        PlaytimeChoices = new ChoiceList<PlaytimeBand?>(band => UpdatePreferences(p => p.Filters.Playtime = band));
        PlayerChoices = new ChoiceList<PlayerMode>(mode => UpdatePreferences(p => p.Filters.Players = mode));
        ReviewChoices = new ChoiceList<int?>(minimum => UpdatePreferences(p => p.Filters.MinimumReviewPercentage = minimum));
        TermChoices = new ChoiceList<StoreTerm>(term => UpdatePreferences(p => SetRequiredTerm(p.Filters, term)));

        UpdateNoCollectionOption();

        var preferences = _selectionEngine.GetPreferences();
        RebuildChoices(preferences.Filters);
        Apply(preferences);
    }

    public ChoiceList<PlaytimeBand?> PlaytimeChoices { get; }

    public ChoiceList<PlayerMode> PlayerChoices { get; }

    public ChoiceList<int?> ReviewChoices { get; }

    /// <summary>Genres and the most common tags of the current library.</summary>
    public ChoiceList<StoreTerm> TermChoices { get; }

    /// <summary>How the next game is chosen. It narrows the draw, never the library.</summary>
    public DrawMode DrawMode
    {
        get => _drawMode;
        set
        {
            if (SetProperty(ref _drawMode, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.DrawMode = value);
            }
        }
    }

    /// <summary>Requires support for the language of the interface.</summary>
    public bool RequireInterfaceLanguage
    {
        get => _requireInterfaceLanguage;
        set
        {
            if (SetProperty(ref _requireInterfaceLanguage, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.Filters.RequiredLanguage = value ? InterfaceLanguage : null);
            }
        }
    }

    public bool RequireControllerSupport
    {
        get => _requireControllerSupport;
        set
        {
            if (SetProperty(ref _requireControllerSupport, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.Filters.RequireControllerSupport = value);
            }
        }
    }

    public event EventHandler<SelectionPreferences>? PreferencesChanged;
    public string? LastSaveError { get => _lastSaveError; private set => SetProperty(ref _lastSaveError, value); }

    public bool RequireInstalled
    {
        get => _requireInstalled;
        set
        {
            if (SetProperty(ref _requireInstalled, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.Filters.RequireInstalled = value);
            }
        }
    }

    public bool ExcludeDeckUnsupported
    {
        get => _excludeDeckUnsupported;
        set
        {
            if (SetProperty(ref _excludeDeckUnsupported, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.Filters.ExcludeDeckUnsupported = value);
            }
        }
    }

    public bool RequireMacCompatible
    {
        get => _requireMacCompatible;
        set
        {
            if (SetProperty(ref _requireMacCompatible, value) && !_isHydrating)
            {
                UpdatePreferences(p => p.Filters.RequireMacCompatible = value);
            }
        }
    }

    public bool IncludeGames
    {
        get => _includeGames;
        set
        {
            if (SetProperty(ref _includeGames, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public bool IncludeSoundtracks
    {
        get => _includeSoundtracks;
        set
        {
            if (SetProperty(ref _includeSoundtracks, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public bool IncludeSoftware
    {
        get => _includeSoftware;
        set
        {
            if (SetProperty(ref _includeSoftware, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public bool IncludeTools
    {
        get => _includeTools;
        set
        {
            if (SetProperty(ref _includeTools, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public bool IncludeVideos
    {
        get => _includeVideos;
        set
        {
            if (SetProperty(ref _includeVideos, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public bool IncludeOther
    {
        get => _includeOther;
        set
        {
            if (SetProperty(ref _includeOther, value) && !_isHydrating)
            {
                UpdateCategoryPreferences();
            }
        }
    }

    public IReadOnlyList<string> CollectionOptions => _collectionOptions;

    public string SelectedCollection
    {
        get => _selectedCollection;
        set
        {
            // Rebuilding ComboBox items can send a temporary null through a TwoWay binding.
            // Hydration restores its captured selection explicitly; this is not a user edit.
            if (_isHydrating) return;

            var noCollection = _noCollectionOption;
            var desired = string.IsNullOrWhiteSpace(value) ? noCollection : value;
            if (string.Equals(desired, noCollection, StringComparison.OrdinalIgnoreCase))
            {
                desired = noCollection;
            }

            if (SetProperty(ref _selectedCollection, desired))
            {
                UpdatePreferences(p => p.Filters.RequiredCollection = desired == noCollection ? null : desired);
            }
        }
    }

    public bool IncludeSteam
    {
        get => _includeSteam;
        set
        {
            if (SetProperty(ref _includeSteam, value) && !_isHydrating)
            {
                UpdateStorefrontPreferences();
            }
        }
    }

    public void Apply(SelectionPreferences preferences)
    {
        ArgumentNullException.ThrowIfNull(preferences);

        _isHydrating = true;
        try
        {
            RequireInstalled = preferences.Filters.RequireInstalled;
            ExcludeDeckUnsupported = preferences.Filters.ExcludeDeckUnsupported;
            RequireMacCompatible = preferences.Filters.RequireMacCompatible;
            RequireInterfaceLanguage = preferences.Filters.RequiredLanguage is not null;
            RequireControllerSupport = preferences.Filters.RequireControllerSupport;
            DrawMode = preferences.DrawMode;
            PlaytimeChoices.Select(preferences.Filters.Playtime);
            PlayerChoices.Select(preferences.Filters.Players);
            SelectOrAdd(ReviewChoices, preferences.Filters.MinimumReviewPercentage, ReviewOptions);
            SelectOrAdd(TermChoices, RequiredTerm(preferences.Filters), TermOptions);

            var categories = preferences.Filters.IncludedCategories ?? new List<ProductCategory>();
            IncludeGames = categories.Contains(ProductCategory.Game);
            IncludeSoundtracks = categories.Contains(ProductCategory.Soundtrack);
            IncludeSoftware = categories.Contains(ProductCategory.Software);
            IncludeTools = categories.Contains(ProductCategory.Tool);
            IncludeVideos = categories.Contains(ProductCategory.Video);
            IncludeOther = categories.Contains(ProductCategory.Other);

            var storefronts = preferences.Filters.IncludedStorefronts ?? new List<Storefront>();
            if (!preferences.Filters.FilterByStorefront)
            {
                IncludeSteam = true;
            }
            else
            {
                IncludeSteam = storefronts.Contains(Storefront.Steam);
            }

            var requiredCollection = preferences.Filters.RequiredCollection;
            if (!string.IsNullOrWhiteSpace(requiredCollection) &&
                !_collectionOptions.Any(option => string.Equals(option, requiredCollection, StringComparison.OrdinalIgnoreCase)))
            {
                _collectionOptions.Add(requiredCollection);
            }

            var selection = string.IsNullOrWhiteSpace(requiredCollection)
                ? _noCollectionOption
                : _collectionOptions.First(option => string.Equals(option, requiredCollection, StringComparison.OrdinalIgnoreCase));
            SetProperty(ref _selectedCollection, selection, nameof(SelectedCollection));
        }
        finally
        {
            _isHydrating = false;
        }
    }

    public void UpdateCollections(IEnumerable<string> collections)
    {
        ArgumentNullException.ThrowIfNull(collections);

        var previousSelection = string.IsNullOrWhiteSpace(_selectedCollection) ? _noCollectionOption : _selectedCollection;
        var normalized = collections
            .Where(name => !string.IsNullOrWhiteSpace(name))
            .Select(name => name.Trim())
            .Where(name => !string.Equals(name, _noCollectionOption, StringComparison.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .OrderBy(name => name, StringComparer.CurrentCultureIgnoreCase)
            .ToList();

        // A partial metadata snapshot must not discard a collection the user selected earlier.
        if (!string.Equals(previousSelection, _noCollectionOption, StringComparison.OrdinalIgnoreCase)
            && !normalized.Contains(previousSelection, StringComparer.OrdinalIgnoreCase))
        {
            normalized.Add(previousSelection);
        }

        normalized.Insert(0, _noCollectionOption);
        var selection = normalized.First(option => string.Equals(option, previousSelection, StringComparison.OrdinalIgnoreCase));
        ReplaceCollectionOptions(normalized, selection);
    }

    private void ReplaceCollectionOptions(IReadOnlyList<string> options, string selection)
    {
        if (_collectionOptions.SequenceEqual(options, StringComparer.Ordinal))
        {
            SetProperty(ref _selectedCollection, selection, nameof(SelectedCollection));
            return;
        }

        var wasHydrating = _isHydrating;
        _isHydrating = true;
        try
        {
            // Invalidate the binding's cached source value before Reset, so restoring the same
            // collection name still reaches controls that lost SelectedItem during the rebuild.
            _selectedCollection = string.Empty;
            OnPropertyChanged(nameof(SelectedCollection));
            _collectionOptions.ReplaceWith(options);
            _selectedCollection = selection;
            // The control lost its selection during Reset even when the model value is unchanged.
            OnPropertyChanged(nameof(SelectedCollection));
        }
        finally
        {
            _isHydrating = wasHydrating;
        }
    }

    /// <summary>Lists the genres and tags that exist in the library, with how many games each one has.</summary>
    public void UpdateStoreTerms(IEnumerable<GameEntry> library)
    {
        _termCounts = StoreTerm.Count(library);
        var selected = RequiredTerm(_selectionEngine.GetPreferences().Filters);
        TermChoices.Replace(TermOptions(selected), selected);
    }

    public void RefreshLocalization()
    {
        UpdateNoCollectionOption();
        var filters = _selectionEngine.GetPreferences().Filters;
        RebuildChoices(filters);
        // The option reads "in my language", so it has to follow the language when it changes.
        if (filters.RequiredLanguage is { } required && required != InterfaceLanguage)
        {
            UpdatePreferences(p => p.Filters.RequiredLanguage = InterfaceLanguage);
        }
    }

    public void ResetFilters() => ReplaceFilters(new SelectionFilters());

    public void ReplaceFilters(SelectionFilters filters)
    {
        ArgumentNullException.ThrowIfNull(filters);
        UpdatePreferences(p => p.Filters = filters);
    }

    private string InterfaceLanguage => SteamLanguages.FromInterface(_localizationService.CurrentLanguage);

    private void RebuildChoices(SelectionFilters filters)
    {
        PlaytimeChoices.Replace(
            PlaytimeBands.All
                .Select(band => new Choice<PlaytimeBand?>(band, _text.PlaytimeBand(band)))
                .Prepend(new Choice<PlaytimeBand?>(null, _localizationService.GetString("Filters_PlaytimeAny"))),
            filters.Playtime);
        PlayerChoices.Replace(
            Enum.GetValues<PlayerMode>().Select(mode => new Choice<PlayerMode>(mode, _localizationService.GetString("Players_" + mode))),
            filters.Players);
        ReviewChoices.Replace(ReviewOptions(filters.MinimumReviewPercentage), filters.MinimumReviewPercentage);
        var term = RequiredTerm(filters);
        TermChoices.Replace(TermOptions(term), term);
    }

    private IEnumerable<Choice<int?>> ReviewOptions(int? selected)
        => ReviewSteps
            // A value typed in the settings file is still a valid choice.
            .Concat(selected is { } custom ? new[] { custom } : Array.Empty<int>())
            .Distinct()
            .Order()
            .Select(step => new Choice<int?>(step, _localizationService.GetString("Filters_ReviewAtLeast", _text.Percentage(step))))
            .Prepend(new Choice<int?>(null, _localizationService.GetString("Filters_ReviewAny")));

    private IEnumerable<Choice<StoreTerm>> TermOptions(StoreTerm selected)
    {
        var genres = NameTerms(_termCounts.Where(term => term.Key.Kind == StoreTermKind.Genre)).ToArray();
        // Steam also has a tag for almost every genre. Listing both would only look like a bug.
        var genreNames = genres.Select(genre => genre.Name).ToHashSet(StringComparer.CurrentCultureIgnoreCase);
        var tags = NameTerms(_termCounts.Where(term => term.Key.Kind == StoreTermKind.Tag))
            .Where(tag => !genreNames.Contains(tag.Name))
            .OrderByDescending(tag => tag.Games)
            .Take(TagOptionLimit);
        var options = genres.OrderBy(genre => genre.Name, StringComparer.CurrentCultureIgnoreCase)
            .Concat(tags.OrderBy(tag => tag.Name, StringComparer.CurrentCultureIgnoreCase))
            .Select(term => new Choice<StoreTerm>(term.Term, $"{term.Name} ({_text.Number(term.Games)})"))
            .Prepend(new Choice<StoreTerm>(default, _localizationService.GetString("Filters_TermAny")))
            .ToList();
        // A partial library must not discard the filter the user picked earlier.
        if (options.All(option => option.Value != selected))
        {
            options.Add(new Choice<StoreTerm>(selected, $"{NameOf(selected) ?? selected.Id.ToString()} ({_text.Number(_termCounts.GetValueOrDefault(selected))})"));
        }

        return options;
    }

    private IEnumerable<(StoreTerm Term, string Name, int Games)> NameTerms(IEnumerable<KeyValuePair<StoreTerm, int>> terms)
        => terms
            .Select(term => (term.Key, Name: NameOf(term.Key), term.Value))
            .Where(term => term.Name is not null)
            .Select(term => (term.Key, term.Name!, term.Value));

    private string? NameOf(StoreTerm term) => term.Kind == StoreTermKind.Genre ? _text.Genre(term.Id) : _text.Tag(term.Id);

    private static StoreTerm RequiredTerm(SelectionFilters filters)
        => filters.RequiredGenreId is { } genre ? StoreTerm.Genre(genre)
            : filters.RequiredTagId is { } tag ? StoreTerm.Tag(tag)
            : default;

    private static void SetRequiredTerm(SelectionFilters filters, StoreTerm term)
    {
        filters.RequiredGenreId = term.Kind == StoreTermKind.Genre ? term.Id : null;
        filters.RequiredTagId = term.Kind == StoreTermKind.Tag ? term.Id : null;
    }

    private static void SelectOrAdd<T>(ChoiceList<T> choices, T value, Func<T, IEnumerable<Choice<T>>> options)
    {
        if (choices.Contains(value)) choices.Select(value);
        else choices.Replace(options(value), value);
    }

    private void UpdatePreferences(Action<SelectionPreferences> updater)
    {
        var preferences = _selectionEngine.GetPreferences();
        updater(preferences);
        try
        {
            _selectionEngine.UpdatePreferences(preferences);
            LastSaveError = null;
        }
        catch (Exception ex) when (ex is System.IO.IOException or UnauthorizedAccessException)
        {
            LastSaveError = ex.Message;
        }
        var effective = _selectionEngine.GetPreferences();
        Apply(effective);
        PreferencesChanged?.Invoke(this, effective);
    }

    private void UpdateCategoryPreferences()
    {
        UpdatePreferences(p =>
        {
            p.Filters.IncludedCategories = BuildSelectedCategories();
        });
    }

    private List<ProductCategory> BuildSelectedCategories()
    {
        var categories = new List<ProductCategory>();
        if (IncludeGames)
        {
            categories.Add(ProductCategory.Game);
        }

        if (IncludeSoundtracks)
        {
            categories.Add(ProductCategory.Soundtrack);
        }

        if (IncludeSoftware)
        {
            categories.Add(ProductCategory.Software);
        }

        if (IncludeTools)
        {
            categories.Add(ProductCategory.Tool);
        }

        if (IncludeVideos)
        {
            categories.Add(ProductCategory.Video);
        }

        if (IncludeOther)
        {
            categories.Add(ProductCategory.Other);
        }

        return categories;
    }

    private void UpdateStorefrontPreferences()
    {
        UpdatePreferences(p =>
        {
            p.Filters.FilterByStorefront = true;
            p.Filters.IncludedStorefronts = BuildSelectedStorefronts();
        });
    }

    private List<Storefront> BuildSelectedStorefronts()
    {
        var storefronts = new List<Storefront>();
        if (IncludeSteam)
        {
            storefronts.Add(Storefront.Steam);
        }

        return storefronts;
    }

    private void OnLanguageChanged(object? sender, EventArgs e)
    {
        RefreshLocalization();
    }

    private void UpdateNoCollectionOption()
    {
        var previousNoCollection = _noCollectionOption;
        var previousSelection = _selectedCollection;

        var noCollection = _localizationService.GetString("Filters_NoCollection");
        if (_collectionOptions.Count > 0 && string.Equals(previousNoCollection, noCollection, StringComparison.Ordinal)) return;

        var isNoneSelected = string.IsNullOrWhiteSpace(previousSelection) ||
                             string.Equals(previousSelection, previousNoCollection, StringComparison.OrdinalIgnoreCase);

        var options = _collectionOptions.ToList();
        if (options.Count == 0)
        {
            options.Add(noCollection);
        }
        else
        {
            options[0] = noCollection;
        }

        var selection = isNoneSelected ? noCollection : previousSelection;
        if (!options.Contains(selection, StringComparer.Ordinal)) options.Add(selection);
        _noCollectionOption = noCollection;
        ReplaceCollectionOptions(options, selection);
    }
    public void Dispose() => _localizationService.LanguageChanged -= OnLanguageChanged;
}
