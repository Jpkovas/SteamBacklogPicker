using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using Domain;

namespace Domain.Selection;

public sealed class SelectionEngine : ISelectionEngine
{
    private readonly string _settingsPath;
    private readonly Func<DateTimeOffset> _clock;
    private readonly object _syncRoot = new();
    private SelectionSettings _state;
    private static readonly HashSet<GameIdentifier> EmptyExcludedIds = new();
    private Random? _seededRandom;
    private int? _seededRandomSeed;
    private int _seededRandomPosition;

    private static readonly JsonSerializerOptions SerializerOptions = new()
    {
        WriteIndented = true,
    };

    public SelectionEngine(string? settingsPath = null, Func<DateTimeOffset>? clock = null)
    {
        _settingsPath = settingsPath ?? BuildDefaultSettingsPath();
        _clock = clock ?? (() => DateTimeOffset.UtcNow);
        _state = LoadSettings();
        RefreshSeededRandomFromState();
    }

    public SelectionPreferences GetPreferences()
    {
        lock (_syncRoot)
        {
            return _state.Preferences.Clone();
        }
    }

    public void UpdatePreferences(SelectionPreferences preferences)
    {
        ArgumentNullException.ThrowIfNull(preferences);

        lock (_syncRoot)
        {
            var previous = CopyState();
            try
            {
                var cloned = preferences.Clone();
                cloned.Normalize();

                var previousSeed = _state.Preferences.Seed;
                _state.Preferences = cloned;
                if (previousSeed != cloned.Seed)
                {
                    _state.RandomPosition = 0;
                    RefreshSeededRandomFromState();
                }

                TrimHistory();
                SaveSettings();
            }
            catch { RestoreState(previous); throw; }
        }
    }

    public IReadOnlyList<SelectionHistoryEntry> GetHistory()
    {
        lock (_syncRoot)
        {
            return _state.History
                .Select(entry => new SelectionHistoryEntry
                {
                    Id = entry.Id,
                    Title = entry.Title,
                    SelectedAt = entry.SelectedAt,
                })
                .ToList();
        }
    }

    public void ClearHistory()
    {
        lock (_syncRoot)
        {
            var previous = CopyState();
            try { _state.History.Clear(); SaveSettings(); }
            catch { RestoreState(previous); throw; }
        }
    }

    public GameEntry PickNext(IEnumerable<GameEntry> games) => PickNext(games, weight: null);

    public GameEntry PickNext(IEnumerable<GameEntry> games, Func<GameEntry, double>? weight)
    {
        ArgumentNullException.ThrowIfNull(games);

        lock (_syncRoot)
        {
            var candidates = ApplyFilters(games);
            if (candidates.Count == 0)
            {
                throw new InvalidOperationException("No games available after applying the current selection filters.");
            }

            var previous = CopyState();
            try
            {
                var selected = ChooseGame(candidates, weight);
                RegisterSelection(selected);
                SaveSettings();
                return selected;
            }
            catch { RestoreState(previous); throw; }
        }
    }

    public void RecordSelection(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);

        lock (_syncRoot)
        {
            // The player already decided, so neither the filters nor the random sequence take part.
            var previous = CopyState();
            try { RegisterSelection(game); SaveSettings(); }
            catch { RestoreState(previous); throw; }
        }
    }

    public IReadOnlyList<GameEntry> FilterGames(IEnumerable<GameEntry> games)
    {
        ArgumentNullException.ThrowIfNull(games);

        lock (_syncRoot)
        {
            return ApplyFilters(games);
        }
    }

    private SelectionSettings LoadSettings()
    {
        try
        {
            if (File.Exists(_settingsPath))
            {
                using var stream = File.OpenRead(_settingsPath);
                var loaded = JsonSerializer.Deserialize<SelectionSettings>(stream, SerializerOptions);
                if (loaded is not null)
                {
                    NormalizeState(loaded);
                    return loaded;
                }
            }
        }
        catch (IOException)
        {
            // If reading fails, fall back to defaults.
        }
        catch (UnauthorizedAccessException)
        {
            // An unavailable user settings file must not prevent opening the library.
        }
        catch (JsonException)
        {
            // Ignore invalid JSON and rebuild defaults.
        }

        var defaults = new SelectionSettings();
        NormalizeState(defaults);
        return defaults;
    }

    private void SaveSettings()
    {
        // Replace the target atomically without replacing a user's settings symlink.
        var file = new FileInfo(_settingsPath);
        var destination = file.LinkTarget is null ? _settingsPath : file.ResolveLinkTarget(true)!.FullName;
        var directory = Path.GetDirectoryName(destination);
        if (!string.IsNullOrEmpty(directory))
        {
            Directory.CreateDirectory(directory);
        }

        var tempPath = $"{destination}.{Guid.NewGuid():N}.tmp";
        try
        {
            using (var stream = File.Create(tempPath))
            {
                JsonSerializer.Serialize(stream, _state, SerializerOptions);
                stream.Flush(flushToDisk: true);
            }

            File.Move(tempPath, destination, overwrite: true);
        }
        finally
        {
            if (File.Exists(tempPath))
            {
                File.Delete(tempPath);
            }
        }
    }

    private SelectionSettings CopyState() => new()
    {
        Preferences = _state.Preferences.Clone(),
        History = new List<SelectionHistoryEntry>(_state.History),
        RandomPosition = _state.RandomPosition
    };

    private void RestoreState(SelectionSettings previous)
    {
        _state = previous;
        // Rebuild lazily on the next seeded draw; a failed commit must not advance its sequence.
        ResetSeededRandom();
    }

    private static string BuildDefaultSettingsPath()
    {
        // By default .NET reports a folder that does not exist yet as no folder, and a new Linux account may have none.
        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData, Environment.SpecialFolderOption.DoNotVerify);
        if (string.IsNullOrWhiteSpace(appData))
        {
            appData = Path.GetTempPath();
        }

        return Path.Combine(appData, "SteamBacklogPicker", "settings.json");
    }

    private void NormalizeState(SelectionSettings settings)
    {
        settings.Preferences ??= new SelectionPreferences();
        settings.Preferences.Normalize();
        settings.History ??= new List<SelectionHistoryEntry>();
        settings.History.RemoveAll(entry => entry is null);
        foreach (var entry in settings.History)
        {
            entry.Title ??= string.Empty;
            if (entry.Id is null || entry.Id.Storefront == Storefront.Unknown)
            {
                var legacyAppId = entry.AppId;
                if (legacyAppId != 0)
                {
                    entry.Id = GameIdentifier.ForSteam(legacyAppId);
                }
                else if (entry.Id is null)
                {
                    entry.Id = GameIdentifier.Unknown;
                }
            }
        }
        if (settings.RandomPosition < 0)
        {
            settings.RandomPosition = 0;
        }

        TrimHistory(settings);
    }

    private void TrimHistory()
    {
        TrimHistory(_state);
    }

    private void TrimHistory(SelectionSettings settings)
    {
        var limit = Math.Max(0, settings.Preferences.HistoryLimit);
        if (limit == 0)
        {
            settings.History.Clear();
            return;
        }

        if (settings.History.Count > limit)
        {
            settings.History.RemoveRange(0, settings.History.Count - limit);
        }
    }

    private List<GameEntry> ApplyFilters(IEnumerable<GameEntry> games)
    {
        var filters = _state.Preferences.Filters;
        var excludedIds = GetExcludedGameIds();
        var skipExclusionCheck = excludedIds.Count == 0;
        var allowedCategories = filters.IncludedCategories;
        var allowedCategorySet = new HashSet<ProductCategory>(allowedCategories);
        var allowedStorefronts = filters.IncludedStorefronts;
        var allowedStorefrontSet = filters.FilterByStorefront
            ? new HashSet<Storefront>(allowedStorefronts ?? new List<Storefront>())
            : null;
        var requiredCollection = filters.RequiredCollection;
        var filterByCollection = !string.IsNullOrWhiteSpace(requiredCollection);
        var results = new List<GameEntry>();

        foreach (var game in games)
        {
            if (!skipExclusionCheck && excludedIds.Contains(game.Id))
            {
                continue;
            }

            if (filters.RequireInstalled && game.InstallState != InstallState.Installed)
            {
                continue;
            }

            if (filters.ExcludeDeckUnsupported && game.DeckCompatibility == SteamDeckCompatibility.Unsupported)
            {
                continue;
            }

            if (filters.RequireMacCompatible && !SupportsPlatform(game, SteamPlatform.MacOS))
            {
                continue;
            }

            if (allowedStorefrontSet is not null && !allowedStorefrontSet.Contains(game.Id.Storefront))
            {
                continue;
            }

            var category = SelectionFilters.NormalizeCategory(game.ProductCategory);

            if (allowedCategorySet is not null && !allowedCategorySet.Contains(category))
            {
                continue;
            }

            if (filterByCollection)
            {
                var tags = game.Tags;
                if (tags is null || !tags.Any(tag => string.Equals(tag, requiredCollection, StringComparison.OrdinalIgnoreCase)))
                {
                    continue;
                }
            }

            if (!filters.MatchesStoreData(game))
            {
                continue;
            }

            results.Add(game);
        }

        return results;
    }

    private static bool SupportsPlatform(GameEntry game, SteamPlatform platform)
    {
        var platforms = game.SupportedPlatforms;
        return platforms is not null && platforms.Contains(platform);
    }

    private HashSet<GameIdentifier> GetExcludedGameIds()
    {
        var toExclude = Math.Min(_state.Preferences.RecentGameExclusionCount, _state.History.Count);
        if (toExclude <= 0)
        {
            return EmptyExcludedIds;
        }

        var set = new HashSet<GameIdentifier>();
        for (var i = _state.History.Count - toExclude; i < _state.History.Count; i++)
        {
            set.Add(_state.History[i].Id);
        }

        return set;
    }

    private GameEntry ChooseGame(IReadOnlyList<GameEntry> candidates, Func<GameEntry, double>? weight)
    {
        var weights = new double[candidates.Count];
        double total = 0;
        for (var i = 0; i < candidates.Count; i++)
        {
            weights[i] = GetWeight(candidates[i], weight);
            total += weights[i];
        }

        if (total <= 0)
        {
            var value = NextRandom();
            var index = (int)Math.Floor(value * candidates.Count);
            if (index >= candidates.Count)
            {
                index = candidates.Count - 1;
            }

            return candidates[index];
        }

        var threshold = NextRandom() * total;
        var cumulative = 0d;
        var lastPossible = 0;
        for (var i = 0; i < candidates.Count; i++)
        {
            // A zero weight means "never", even when the threshold lands exactly on the boundary.
            if (weights[i] <= 0)
            {
                continue;
            }

            lastPossible = i;
            cumulative += weights[i];
            if (threshold <= cumulative)
            {
                return candidates[i];
            }
        }

        return candidates[lastPossible];
    }

    private static double GetWeight(GameEntry game, Func<GameEntry, double>? weight)
    {
        var value = weight?.Invoke(game) ?? 1d;
        return double.IsFinite(value) ? Math.Max(0, value) : 0;
    }

    private double NextRandom()
    {
        if (_state.Preferences.Seed is int seed)
        {
            EnsureSeededRandomInitialized(seed);

            var value = _seededRandom!.NextDouble();
            _seededRandomPosition++;
            _state.RandomPosition = _seededRandomPosition;
            return value;
        }

        ResetSeededRandom();
        return Random.Shared.NextDouble();
    }

    private void RegisterSelection(GameEntry selected)
    {
        var limit = Math.Max(0, _state.Preferences.HistoryLimit);
        if (limit == 0)
        {
            _state.History.Clear();
        }
        else
        {
            while (_state.History.Count >= limit)
            {
                _state.History.RemoveAt(0);
            }
        }

        if (limit > 0)
        {
            _state.History.Add(new SelectionHistoryEntry
            {
                Id = selected.Id,
                Title = selected.Title,
                SelectedAt = _clock(),
            });
        }
    }

    private void EnsureSeededRandomInitialized(int seed)
    {
        if (_seededRandom is null || _seededRandomSeed != seed)
        {
            RefreshSeededRandomFromState();
        }
        else if (_seededRandomPosition < _state.RandomPosition)
        {
            AdvanceSeededRandomTo(_state.RandomPosition);
        }
        else if (_seededRandomPosition > _state.RandomPosition)
        {
            _seededRandom = new Random(seed);
            _seededRandomSeed = seed;
            _seededRandomPosition = 0;
            AdvanceSeededRandomTo(_state.RandomPosition);
        }
    }

    private void RefreshSeededRandomFromState()
    {
        if (_state.Preferences.Seed is int seed)
        {
            _seededRandom = new Random(seed);
            _seededRandomSeed = seed;
            _seededRandomPosition = 0;
            AdvanceSeededRandomTo(_state.RandomPosition);
        }
        else
        {
            ResetSeededRandom();
        }
    }

    private void AdvanceSeededRandomTo(int targetPosition)
    {
        if (_seededRandom is null)
        {
            return;
        }

        if (targetPosition < 0)
        {
            targetPosition = 0;
        }

        while (_seededRandomPosition < targetPosition)
        {
            _seededRandom.NextDouble();
            _seededRandomPosition++;
        }
    }

    private void ResetSeededRandom()
    {
        _seededRandom = null;
        _seededRandomSeed = null;
        _seededRandomPosition = 0;
    }
}
