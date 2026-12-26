using System.Globalization;
using SteamBacklogPicker.Integration.SteamHooks;
using Xunit;

namespace SteamHooks.Tests;

public sealed class SteamNamedPipeHookClientTests
{
    [Fact]
    public async Task TryParseEvent_ShouldParseDecimalProgressUnderBrazilianCulture()
    {
        var previous = CultureInfo.CurrentCulture;
        try
        {
            CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("pt-BR");
            await using var client = new SteamNamedPipeHookClient(new SteamHookOptions());
            const string line = "appid=570\tprogress=12.5\tbytes=1024\tdepotid=111";

            Assert.True(client.TryParseEvent(line, out var parsed));
            Assert.Equal(12.5d, parsed.Progress);
            Assert.Equal(1024L, parsed.BytesTransferred);
            Assert.Equal(111, parsed.DepotId);
        }
        finally
        {
            CultureInfo.CurrentCulture = previous;
        }
    }
}
