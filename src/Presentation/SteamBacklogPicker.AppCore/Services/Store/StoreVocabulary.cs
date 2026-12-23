using System.Globalization;
using System.Reflection;
using System.Text;
using Domain;

namespace SteamBacklogPicker.UI.Services.Store;

/// <summary>Names for the genre and tag identifiers found in Steam's local files, which carry numbers only.</summary>
public sealed class StoreVocabulary
{
    private const string ResourceName = "SteamBacklogPicker.UI.Services.Store.store-vocabulary.tsv";
    private static readonly Lazy<StoreVocabulary> LazyDefault = new(LoadEmbedded);

    private readonly IReadOnlyDictionary<int, Term> _genres;
    private readonly IReadOnlyDictionary<int, Term> _tags;

    private StoreVocabulary(IReadOnlyDictionary<int, Term> genres, IReadOnlyDictionary<int, Term> tags)
    {
        _genres = genres;
        _tags = tags;
    }

    public static StoreVocabulary Default => LazyDefault.Value;

    public IEnumerable<int> GenreIds => _genres.Keys;

    public IEnumerable<int> TagIds => _tags.Keys;

    /// <summary>Returns null for identifiers created by Steam after this vocabulary was collected.</summary>
    public string? GenreName(int id, string language) => _genres.TryGetValue(id, out var term) ? term.In(language) : null;

    /// <summary>Returns null for identifiers created by Steam after this vocabulary was collected.</summary>
    public string? TagName(int id, string language) => _tags.TryGetValue(id, out var term) ? term.In(language) : null;

    public IReadOnlyList<string> GenreNames(GameEntry game, string language)
    {
        ArgumentNullException.ThrowIfNull(game);
        return game.Metadata.GenreIds.Select(id => GenreName(id, language)).OfType<string>().ToArray();
    }

    public static StoreVocabulary Parse(TextReader reader)
    {
        ArgumentNullException.ThrowIfNull(reader);
        var genres = new Dictionary<int, Term>();
        var tags = new Dictionary<int, Term>();
        while (reader.ReadLine() is { } line)
        {
            if (line.Length == 0 || line[0] == '#') continue;
            var fields = line.Split('\t');
            if (fields.Length != 4 || !int.TryParse(fields[1], NumberStyles.None, CultureInfo.InvariantCulture, out var id))
                throw new FormatException($"Invalid vocabulary line: '{line}'.");
            var target = fields[0] switch
            {
                "genre" => genres,
                "tag" => tags,
                _ => throw new FormatException($"Unknown vocabulary kind: '{fields[0]}'."),
            };
            target.Add(id, new Term(fields[2], fields[3]));
        }

        return new StoreVocabulary(genres, tags);
    }

    private static StoreVocabulary LoadEmbedded()
    {
        using var stream = typeof(StoreVocabulary).GetTypeInfo().Assembly.GetManifestResourceStream(ResourceName)
            ?? throw new InvalidOperationException("The store vocabulary is missing from the application.");
        using var reader = new StreamReader(stream, Encoding.UTF8);
        return Parse(reader);
    }

    private sealed record Term(string English, string Portuguese)
    {
        public string In(string language) => language.StartsWith("pt", StringComparison.OrdinalIgnoreCase) ? Portuguese : English;
    }
}
