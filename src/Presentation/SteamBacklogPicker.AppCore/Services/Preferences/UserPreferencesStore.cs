using System.Text.Json;
using SteamBacklogPicker.UI.Services.Library;

namespace SteamBacklogPicker.UI.Services.Preferences;

/// <summary>Choices about the interface itself. Everything about games lives in the backlog and selection stores.</summary>
public sealed record class UserPreferences
{
    /// <summary>Null follows the operating system.</summary>
    public string? Language { get; init; }

    public LibrarySort LibrarySort { get; init; } = LibrarySort.Title;

    public bool RevealAnimation { get; init; } = true;
}

public sealed class UserPreferencesStore
{
    private const int MaxFileBytes = 64 * 1024;
    private readonly object _syncRoot = new();
    private readonly string? _path;
    private UserPreferences _current;

    /// <param name="path">Null keeps the preferences in memory.</param>
    public UserPreferencesStore(string? path = null)
    {
        _path = path is null ? null : Path.GetFullPath(path);
        _current = Load(_path);
    }

    public UserPreferences Current
    {
        get { lock (_syncRoot) return _current; }
    }

    /// <summary>Applies the change even when it cannot be saved, and reports whether it will survive a restart.</summary>
    public bool Update(Func<UserPreferences, UserPreferences> change)
    {
        ArgumentNullException.ThrowIfNull(change);
        lock (_syncRoot)
        {
            var next = change(_current) ?? throw new InvalidOperationException("Preferences cannot be null.");
            if (next == _current) return true;
            _current = next;
            return TrySave(next);
        }
    }

    private static UserPreferences Load(string? path)
    {
        var defaults = new UserPreferences();
        if (path is null) return defaults;
        try
        {
            var file = new FileInfo(path);
            if (!file.Exists || file.Length > MaxFileBytes) return defaults;
            using var document = JsonDocument.Parse(File.ReadAllBytes(path), new JsonDocumentOptions { MaxDepth = 8 });
            var root = document.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return defaults;
            // Fields are read one by one so that a damaged value only resets itself.
            return new UserPreferences
            {
                Language = root.TryGetProperty(nameof(UserPreferences.Language), out var language) && language.ValueKind == JsonValueKind.String
                    ? language.GetString() : null,
                LibrarySort = root.TryGetProperty(nameof(UserPreferences.LibrarySort), out var sort) && sort.ValueKind == JsonValueKind.String
                    && Enum.TryParse<LibrarySort>(sort.GetString(), out var parsed) && Enum.IsDefined(parsed) ? parsed : defaults.LibrarySort,
                RevealAnimation = root.TryGetProperty(nameof(UserPreferences.RevealAnimation), out var reveal)
                    && reveal.ValueKind is JsonValueKind.True or JsonValueKind.False ? reveal.GetBoolean() : defaults.RevealAnimation,
            };
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            return defaults;
        }
    }

    private bool TrySave(UserPreferences preferences)
    {
        if (_path is null) return true;
        var temporary = _path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
            File.WriteAllBytes(temporary, JsonSerializer.SerializeToUtf8Bytes(new
            {
                preferences.Language,
                LibrarySort = preferences.LibrarySort.ToString(),
                preferences.RevealAnimation
            }, new JsonSerializerOptions { WriteIndented = true }));
            File.Move(temporary, _path, overwrite: true);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return false;
        }
        finally
        {
            try { File.Delete(temporary); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
        }
    }
}
