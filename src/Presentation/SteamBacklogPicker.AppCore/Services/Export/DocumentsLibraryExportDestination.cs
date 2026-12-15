using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace SteamBacklogPicker.UI.Services.Export;

/// <summary>Dialog-free fallback: writes into the user's Documents folder (or home when it does not exist).</summary>
public sealed class DocumentsLibraryExportDestination : ILibraryExportDestination
{
    private readonly string? _directory;

    public DocumentsLibraryExportDestination()
    {
    }

    public DocumentsLibraryExportDestination(string directory)
    {
        _directory = directory;
    }

    public Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var directory = _directory ?? ResolveDefaultDirectory();
        Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, suggestedFileName);
        Stream stream = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None, 81920, useAsync: true);
        return Task.FromResult<LibraryExportTarget?>(new LibraryExportTarget(stream, path));
    }

    private static string ResolveDefaultDirectory()
    {
        var documents = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
        if (!string.IsNullOrWhiteSpace(documents) && Directory.Exists(documents))
        {
            return documents;
        }

        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        return string.IsNullOrWhiteSpace(home) ? Path.GetTempPath() : home;
    }
}
