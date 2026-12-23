namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>One entry of a selection list.</summary>
public sealed record Choice<T>(T Value, string Label)
{
    // Controls without a template, type-ahead and screen readers all use the text of the item.
    public override string ToString() => Label;
}

/// <summary>Options for a ComboBox. Labels follow the interface language while the chosen value stays the same.</summary>
public sealed class ChoiceList<T> : ObservableObject
{
    private readonly SnapshotCollection<Choice<T>> _options = new();
    private readonly Action<T> _userChose;
    private Choice<T>? _selected;
    private bool _isUpdating;

    public ChoiceList(Action<T> userChose) => _userChose = userChose ?? throw new ArgumentNullException(nameof(userChose));

    public IReadOnlyList<Choice<T>> Options => _options;

    public Choice<T>? Selected
    {
        get => _selected;
        set
        {
            // Rebuilding the items sends a temporary null through a TwoWay binding; that is not a choice.
            if (_isUpdating || value is null || value == _selected) return;
            SetProperty(ref _selected, value);
            _userChose(value.Value);
        }
    }

    /// <summary>Replaces the options and keeps <paramref name="value"/> selected, without reporting a user choice.</summary>
    public void Replace(IEnumerable<Choice<T>> options, T value)
    {
        ArgumentNullException.ThrowIfNull(options);
        var next = options.ToArray();
        Update(() =>
        {
            if (!_options.SequenceEqual(next))
            {
                // Controls drop their selection during the reset. Publishing null first makes the
                // binding notice the restored value even when it is the same one.
                SetProperty(ref _selected, null, nameof(Selected));
                _options.ReplaceWith(next);
            }

            SetProperty(ref _selected, Find(value) ?? next.FirstOrDefault(), nameof(Selected));
        });
    }

    /// <summary>Follows a change made elsewhere, without reporting a user choice.</summary>
    public void Select(T value)
    {
        if (Find(value) is { } option) Update(() => SetProperty(ref _selected, option, nameof(Selected)));
    }

    public bool Contains(T value) => Find(value) is not null;

    private Choice<T>? Find(T value) => _options.FirstOrDefault(option => EqualityComparer<T>.Default.Equals(option.Value, value));

    private void Update(Action update)
    {
        var wasUpdating = _isUpdating;
        _isUpdating = true;
        try { update(); }
        finally { _isUpdating = wasUpdating; }
    }
}
