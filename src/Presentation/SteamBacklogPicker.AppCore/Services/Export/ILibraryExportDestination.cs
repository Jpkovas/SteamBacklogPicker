using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace SteamBacklogPicker.UI.Services.Export;

/// <summary>A writable export target. <see cref="DisplayName"/> is shown to the user after saving.</summary>
public sealed record LibraryExportTarget(Stream Stream, string DisplayName);

public interface ILibraryExportDestination
{
    /// <summary>Returns <c>null</c> when the user cancels the save dialog.</summary>
    Task<LibraryExportTarget?> OpenAsync(string suggestedFileName, LibraryExportFormat format, CancellationToken cancellationToken);
}
