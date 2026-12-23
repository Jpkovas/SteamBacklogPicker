using System;
using System.Collections.Concurrent;
using System.Globalization;
using System.IO;
using Domain;
using SteamDiscovery;

namespace SteamBacklogPicker.UI.Services.GameArt;

public sealed class SteamGameArtLocator : IGameArtLocator
{
    // Ordered by how well each picture fills a wide card.
    private static readonly string[] Pictures =
        ["library_hero.jpg", "capsule_616x353.jpg", "library_header.jpg", "header.jpg", "library_capsule.jpg", "library_600x900.jpg"];
    private readonly ISteamLibraryLocator _libraryLocator;
    private readonly ConcurrentDictionary<uint, (DateTimeOffset CheckedAt, string? Path)> _resolved = new();

    public SteamGameArtLocator(ISteamLibraryLocator libraryLocator)
    {
        _libraryLocator = libraryLocator ?? throw new ArgumentNullException(nameof(libraryLocator));
    }

    public string? FindHeroImage(GameEntry game)
    {
        ArgumentNullException.ThrowIfNull(game);

        return game.Id.Storefront switch
        {
            Storefront.Steam when game.SteamAppId is uint appId => FindCachedHeroImage(appId),
            _ => null,
        };
    }

    private string? FindCachedHeroImage(uint appId)
    {
        var now = DateTimeOffset.UtcNow;
        if (_resolved.TryGetValue(appId, out var found) && now - found.CheckedAt < TimeSpan.FromMinutes(2))
            return found.Path;
        var path = FindSteamHeroImage(appId);
        if (_resolved.Count > 5000) _resolved.Clear();
        _resolved[appId] = (now, path);
        return path;
    }

    private string? FindSteamHeroImage(uint appId)
    {
        if (appId == 0)
        {
            return null;
        }

        var app = appId.ToString(CultureInfo.InvariantCulture);
        foreach (var library in _libraryLocator.GetLibraryFolders())
        {
            if (string.IsNullOrWhiteSpace(library))
            {
                continue;
            }

            var cache = Path.Combine(library, "appcache", "librarycache");
            var folders = FindPictureFolders(Path.Combine(cache, app));
            foreach (var picture in Pictures)
            {
                var path = folders.Select(folder => new FileInfo(Path.Combine(folder, picture)))
                    .Where(file => file.Exists).MaxBy(file => file.LastWriteTimeUtc)?.FullName;
                if (path is not null)
                {
                    return path;
                }

                // Older clients kept every picture in one folder.
                path = Path.Combine(cache, $"{app}_{picture}");
                if (File.Exists(path))
                {
                    return path;
                }
            }
        }

        return BuildCdnUri(appId);
    }

    /// <summary>The folder of the app and the ones inside it. Newer pictures have one each, named after their version.</summary>
    private static string[] FindPictureFolders(string folder)
    {
        try
        {
            return Directory.Exists(folder) ? [folder, .. Directory.EnumerateDirectories(folder)] : [];
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return [];
        }
    }

    private static string BuildCdnUri(uint appId)
        => $"https://cdn.cloudflare.steamstatic.com/steam/apps/{appId}/library_hero.jpg";
}
