using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;
using Domain.Selection;
using FluentAssertions;
using Infrastructure.Telemetry;
using SteamBacklogPicker.UI.Services.GameArt;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests;

/// <summary>
/// A new account may have no ".config" or ".local/share" yet, and .NET reports a missing folder as no folder at all.
/// Nothing the user expects to keep may end up in the temporary or the current directory because of it.
/// </summary>
[Collection(ProcessEnvironmentCollection.Name)]
public sealed class NewAccountFoldersTests : IDisposable
{
    private readonly string _home = Directory.CreateTempSubdirectory("sbp-new-account-").FullName;
    private readonly string? _config = Environment.GetEnvironmentVariable("XDG_CONFIG_HOME");
    private readonly string? _data = Environment.GetEnvironmentVariable("XDG_DATA_HOME");

    public NewAccountFoldersTests()
    {
        Environment.SetEnvironmentVariable("XDG_CONFIG_HOME", Path.Combine(_home, "config"));
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", Path.Combine(_home, "data"));
    }

    [LinuxFact]
    public void Settings_ShouldBeSavedInTheHomeFolder()
    {
        new SelectionEngine().UpdatePreferences(new SelectionPreferences());

        File.Exists(Path.Combine(_home, "config", "SteamBacklogPicker", "settings.json")).Should().BeTrue();
    }

    [LinuxFact]
    public async Task Artwork_ShouldBeCachedInTheHomeFolder()
    {
        using var client = new HttpClient(new PictureHandler());

        await new ArtworkCache(client: client).GetAsync("https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/10/header.jpg", allowNetwork: true);

        Directory.GetFiles(Path.Combine(_home, "data", "SteamBacklogPicker", "artwork")).Should().NotBeEmpty();
    }

    [LinuxFact]
    public void Logs_ShouldBeKeptInTheHomeFolder()
        => TelemetryOptions.DefaultLogsDirectory.Should().Be(Path.Combine(_home, "data", "SteamBacklogPicker", "logs"));

    public void Dispose()
    {
        Environment.SetEnvironmentVariable("XDG_CONFIG_HOME", _config);
        Environment.SetEnvironmentVariable("XDG_DATA_HOME", _data);
        Directory.Delete(_home, recursive: true);
    }

    private sealed class PictureHandler : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var content = new ByteArrayContent(new byte[] { 1, 2, 3 });
            content.Headers.ContentType = new MediaTypeHeaderValue("image/jpeg");
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = content });
        }
    }
}

/// <summary>Tests that change variables of the whole process cannot run next to others.</summary>
[CollectionDefinition(Name, DisableParallelization = true)]
public sealed class ProcessEnvironmentCollection
{
    public const string Name = "Process environment";
}
