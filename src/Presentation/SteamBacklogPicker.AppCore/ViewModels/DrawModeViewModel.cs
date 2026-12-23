using Domain.Selection;

namespace SteamBacklogPicker.UI.ViewModels;

/// <summary>A way to choose the next game, with how many games it can choose from right now.</summary>
public sealed class DrawModeViewModel : ObservableObject
{
    private string _label = string.Empty;
    private string _description = string.Empty;
    private string _countText = string.Empty;
    private string _accessibleName = string.Empty;
    private int _count;
    private bool _isSelected;

    internal DrawModeViewModel(DrawMode mode) => Mode = mode;

    public DrawMode Mode { get; }

    public string Label { get => _label; private set => SetProperty(ref _label, value); }

    public string Description { get => _description; private set => SetProperty(ref _description, value); }

    public int Count { get => _count; private set => SetProperty(ref _count, value); }

    public string CountText { get => _countText; private set => SetProperty(ref _countText, value); }

    public string AccessibleName { get => _accessibleName; private set => SetProperty(ref _accessibleName, value); }

    public bool IsSelected { get => _isSelected; private set => SetProperty(ref _isSelected, value); }

    public override string ToString() => Label;

    internal void Update(string label, string description, int count, string countText, string accessibleName, bool isSelected)
    {
        Label = label;
        Description = description;
        Count = count;
        CountText = countText;
        AccessibleName = accessibleName;
        IsSelected = isSelected;
    }
}
