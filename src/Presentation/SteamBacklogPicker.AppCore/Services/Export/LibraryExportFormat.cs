namespace SteamBacklogPicker.UI.Services.Export;

public enum LibraryExportFormat
{
    Csv,
    Json,
}

public static class LibraryExportFormatExtensions
{
    public static string FileExtension(this LibraryExportFormat format) => format == LibraryExportFormat.Json ? "json" : "csv";

    public static bool TryParse(string? value, out LibraryExportFormat format)
    {
        switch (value?.Trim().ToLowerInvariant())
        {
            case "csv":
                format = LibraryExportFormat.Csv;
                return true;
            case "json":
                format = LibraryExportFormat.Json;
                return true;
            default:
                format = default;
                return false;
        }
    }
}
