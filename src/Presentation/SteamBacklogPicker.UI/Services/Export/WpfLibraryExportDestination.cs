using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using Microsoft.Win32;

namespace SteamBacklogPicker.UI.Services.Export;

/// <summary>Asks for the destination with the native Windows save dialog.</summary>
public sealed class WpfLibraryExportDestination : ILibraryExportDestination
{
    public Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var extension = format.FileExtension();
        var dialog = new SaveFileDialog
        {
            FileName = suggestedFileName,
            DefaultExt = "." + extension,
            AddExtension = true,
            OverwritePrompt = true,
            Filter = $"{extension.ToUpperInvariant()} (*.{extension})|*.{extension}",
            InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
        };

        var owner = Application.Current?.MainWindow;
        var accepted = owner is null ? dialog.ShowDialog() : dialog.ShowDialog(owner);
        if (accepted != true)
        {
            return Task.FromResult<LibraryExportTarget?>(null);
        }

        Stream stream = new FileStream(dialog.FileName, FileMode.Create, FileAccess.Write, FileShare.None, 81920, useAsync: true);
        return Task.FromResult<LibraryExportTarget?>(new LibraryExportTarget(stream, dialog.FileName));
    }
}
