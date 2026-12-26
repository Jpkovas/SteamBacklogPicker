using System.Windows;
using System.Windows.Controls;
using SteamBacklogPicker.UI.ViewModels;

namespace SteamBacklogPicker.UI.Controls;

/// <summary>One bar of a ranking. The first child is the bar and the second is its value, placed right after the tip.</summary>
public sealed class BarPanel : Panel
{
    private const double Gap = 8;

    public static readonly DependencyProperty FractionProperty = DependencyProperty.Register(nameof(Fraction), typeof(double),
        typeof(BarPanel), new FrameworkPropertyMetadata(0d, FrameworkPropertyMetadataOptions.AffectsArrange));

    /// <summary>Length relative to the largest bar of the group, from 0 to 1.</summary>
    public double Fraction { get => (double)GetValue(FractionProperty); set => SetValue(FractionProperty, value); }

    protected override Size MeasureOverride(Size availableSize)
    {
        var width = 0d;
        var height = 0d;
        foreach (UIElement child in InternalChildren)
        {
            child.Measure(availableSize);
            width += child.DesiredSize.Width;
            height = Math.Max(height, child.DesiredSize.Height);
        }

        return new Size(double.IsInfinity(availableSize.Width) ? width : availableSize.Width, height);
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        if (InternalChildren.Count != 2) return finalSize;
        var (bar, value) = (InternalChildren[0], InternalChildren[1]);
        var valueWidth = value.DesiredSize.Width;
        var barWidth = InsightBar.WidthWithin(finalSize.Width - valueWidth - Gap, Fraction);
        bar.Arrange(new Rect(0, 0, barWidth, finalSize.Height));
        value.Arrange(new Rect(barWidth + (barWidth > 0 ? Gap : 0), 0, valueWidth, finalSize.Height));
        return finalSize;
    }
}
