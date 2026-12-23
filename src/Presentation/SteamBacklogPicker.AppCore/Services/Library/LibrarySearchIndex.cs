using System.Globalization;
using System.Text;
using Domain;
using SteamBacklogPicker.UI.Services.Store;

namespace SteamBacklogPicker.UI.Services.Library;

public enum SearchMatch
{
    None = 0,
    /// <summary>Found in the developer, genres or tags.</summary>
    Details = 1,
    /// <summary>Found in the title or in the App ID.</summary>
    Identity = 2,
}

/// <summary>
/// Search over titles, developers, genres and tags that ignores accents, case and punctuation.
/// Texts are folded once per game, because the search runs on every keystroke.
/// </summary>
public sealed class LibrarySearchIndex
{
    // One letter would match nearly every game through its tags.
    private const int MinimumDetailLength = 2;

    private readonly StoreVocabulary _vocabulary;
    private readonly Dictionary<GameIdentifier, Entry> _entries = new();
    private string _language = string.Empty;

    public LibrarySearchIndex(StoreVocabulary vocabulary)
        => _vocabulary = vocabulary ?? throw new ArgumentNullException(nameof(vocabulary));

    /// <summary>Prepares a query. Every word has to match, in any order.</summary>
    public static IReadOnlyList<string> ParseQuery(string? text)
        => Fold(text ?? string.Empty).Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    public SearchMatch Match(GameEntry game, IReadOnlyList<string> words, string language)
    {
        ArgumentNullException.ThrowIfNull(game);
        ArgumentNullException.ThrowIfNull(words);
        if (words.Count == 0) return SearchMatch.Identity;
        var entry = EntryFor(game, language);
        var onlyIdentity = true;
        foreach (var word in words)
        {
            if (entry.Identity.Contains(word, StringComparison.Ordinal)) continue;
            // Details match from the start of a word: "acao" is a genre, but it is also inside "simulacao".
            if (word.Length < MinimumDetailLength || !entry.Details.Contains(' ' + word, StringComparison.Ordinal)) return SearchMatch.None;
            onlyIdentity = false;
        }

        return onlyIdentity ? SearchMatch.Identity : SearchMatch.Details;
    }

    /// <summary>Forgets games that left the library.</summary>
    public void Retain(IReadOnlySet<GameIdentifier> known)
    {
        ArgumentNullException.ThrowIfNull(known);
        foreach (var id in _entries.Keys.Where(id => !known.Contains(id)).ToArray()) _entries.Remove(id);
    }

    private Entry EntryFor(GameEntry game, string language)
    {
        if (!string.Equals(_language, language, StringComparison.Ordinal))
        {
            _entries.Clear();
            _language = language;
        }

        if (_entries.TryGetValue(game.Id, out var entry) && entry.Title == game.Title && entry.Metadata.Equals(game.Metadata)) return entry;
        var details = game.Metadata.GenreIds.Select(id => _vocabulary.GenreName(id, language))
            .Concat(game.Metadata.StoreTagIds.Select(id => _vocabulary.TagName(id, language)))
            .Append(game.Metadata.Developer)
            .OfType<string>();
        entry = new Entry(game.Title, game.Metadata,
            Fold(game.Title + " " + game.SteamAppId?.ToString(CultureInfo.InvariantCulture)),
            ' ' + Fold(string.Join(' ', details)));
        _entries[game.Id] = entry;
        return entry;
    }

    private static string Fold(string text)
    {
        var decomposed = text.Normalize(NormalizationForm.FormD);
        var folded = new StringBuilder(decomposed.Length);
        foreach (var character in decomposed)
        {
            if (char.IsLetterOrDigit(character) || char.IsSurrogate(character)) folded.Append(char.ToLowerInvariant(character));
            // Nobody types "Assassin’s Creed®" or "S.T.A.L.K.E.R." the way the store does.
            else if (!IsIgnored(character)) folded.Append(' ');
        }

        return folded.ToString().Normalize(NormalizationForm.FormC);
    }

    private static bool IsIgnored(char character)
        => character is '\'' or '’' or '‘' or '`' or '.' or '™' or '®' or '©'
            || CharUnicodeInfo.GetUnicodeCategory(character) == UnicodeCategory.NonSpacingMark;

    private sealed record Entry(string Title, GameMetadata Metadata, string Identity, string Details);
}
