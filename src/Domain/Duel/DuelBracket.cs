namespace Domain.Duel;

public enum DuelSide
{
    Left = 0,
    Right = 1,
}

/// <summary>
/// A single-elimination bracket. Every choice returns a new bracket, so undoing is just keeping the previous one.
/// </summary>
public sealed class DuelBracket
{
    public static readonly IReadOnlyList<int> SupportedSizes = new[] { 8, 4, 2 };

    private readonly IReadOnlyList<GameEntry> _contenders;
    private readonly IReadOnlyList<GameEntry> _winners;

    private DuelBracket(IReadOnlyList<GameEntry> contenders, IReadOnlyList<GameEntry> winners, int round, int size, int decided)
    {
        _contenders = contenders;
        _winners = winners;
        Round = round;
        Size = size;
        DecidedMatches = decided;
    }

    /// <summary>Contenders in the first round.</summary>
    public int Size { get; }

    /// <summary>Current round, starting at 1.</summary>
    public int Round { get; }

    /// <summary>Contenders still alive in the current round: 8, 4 or 2.</summary>
    public int ContendersInRound => _contenders.Count;

    /// <summary>Current match within the round, starting at 1.</summary>
    public int Match => Math.Min(_winners.Count + 1, MatchesInRound);

    public int MatchesInRound => _contenders.Count / 2;

    public int DecidedMatches { get; }

    public int TotalMatches => Size - 1;

    public bool IsFinished => _contenders.Count == 1;

    public GameEntry? Champion => IsFinished ? _contenders[0] : null;

    /// <summary>Everyone who can still win.</summary>
    public IEnumerable<GameEntry> Contenders => _winners.Concat(_contenders.Skip(_winners.Count * 2));

    public GameEntry? Left => IsFinished ? null : _contenders[_winners.Count * 2];

    public GameEntry? Right => IsFinished ? null : _contenders[(_winners.Count * 2) + 1];

    /// <summary>Largest supported bracket for the available games, or 0 when a duel is not possible.</summary>
    public static int SizeFor(int availableGames)
        => SupportedSizes.FirstOrDefault(size => size <= availableGames);

    public static DuelBracket Create(IEnumerable<GameEntry> contenders)
    {
        ArgumentNullException.ThrowIfNull(contenders);
        var entries = contenders.ToArray();
        if (!SupportedSizes.Contains(entries.Length))
            throw new ArgumentException("A duel needs 2, 4 or 8 games.", nameof(contenders));
        if (entries.Select(game => game.Id).Distinct().Count() != entries.Length)
            throw new ArgumentException("A game cannot face itself.", nameof(contenders));
        return new DuelBracket(entries, Array.Empty<GameEntry>(), 1, entries.Length, 0);
    }

    public DuelBracket Choose(DuelSide side)
    {
        if (IsFinished) throw new InvalidOperationException("The duel already has a champion.");
        var winners = _winners.Append(side == DuelSide.Left ? Left! : Right!).ToArray();
        return winners.Length < MatchesInRound
            ? new DuelBracket(_contenders, winners, Round, Size, DecidedMatches + 1)
            : new DuelBracket(winners, Array.Empty<GameEntry>(), Round + 1, Size, DecidedMatches + 1);
    }
}
