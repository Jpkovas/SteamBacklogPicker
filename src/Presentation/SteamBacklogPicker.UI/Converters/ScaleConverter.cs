using System.Globalization;
using System.Windows.Data;

namespace SteamBacklogPicker.UI.Converters;

/// <summary>Multiplies a length by the factor in the parameter.</summary>
public sealed class ScaleConverter : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        => value is double length ? length * double.Parse((string)parameter!, CultureInfo.InvariantCulture) : 0d;

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        => throw new NotSupportedException();
}
