using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Platform.Storage;
using SteamBacklogPicker.UI.Services.Export;

namespace SteamBacklogPicker.Linux.Services.Export;

/// <summary>Uses the platform save dialog of the main window; falls back to Documents without a window.</summary>
public sealed class AvaloniaLibraryExportDestination : ILibraryExportDestination
{
    private readonly ILibraryExportDestination _fallback;

    public AvaloniaLibraryExportDestination()
        : this(new DocumentsLibraryExportDestination())
    {
    }

    public AvaloniaLibraryExportDestination(ILibraryExportDestination fallback)
    {
        _fallback = fallback ?? throw new ArgumentNullException(nameof(fallback));
    }

    public async Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken)
    {
        var storage = (Application.Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime)?.MainWindow is Window window
            ? TopLevel.GetTopLevel(window)?.StorageProvider
            : null;
        if (storage is null || !storage.CanSave)
        {
            return await _fallback.OpenAsync(suggestedFileName, format, cancellationToken).ConfigureAwait(true);
        }

        var extension = format.FileExtension();
        var file = await storage.SaveFilePickerAsync(new FilePickerSaveOptions
        {
            SuggestedFileName = suggestedFileName,
            DefaultExtension = extension,
            ShowOverwritePrompt = true,
            FileTypeChoices = new[]
            {
                new FilePickerFileType(extension.ToUpperInvariant()) { Patterns = new[] { "*." + extension } },
            },
        }).ConfigureAwait(true);
        if (file is null) return null;

        cancellationToken.ThrowIfCancellationRequested();
        var stream = await file.OpenWriteAsync().ConfigureAwait(true);
        // OpenWriteAsync does not promise truncation; never leave stale bytes after a shorter export.
        if (stream.CanSeek) stream.SetLength(0);
        return new LibraryExportTarget(stream, file.TryGetLocalPath() ?? file.Name);
    }
}
