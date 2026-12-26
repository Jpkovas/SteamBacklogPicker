using System.Globalization;
using System.IO.Pipes;
using SteamBacklogPicker.Integration.SteamHooks;
using Xunit;

namespace SteamHooks.Tests;

public sealed class SteamNamedPipeHookClientTests
{
    [Fact]
    public async Task SubscribeAsync_ShouldParseDecimalProgressUnderBrazilianCulture()
    {
        var previous = CultureInfo.CurrentCulture;
        try
        {
            CultureInfo.CurrentCulture = CultureInfo.GetCultureInfo("pt-BR");
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
            var options = new SteamHookOptions { PipeName = Guid.NewGuid().ToString("N"), HandshakePayload = null };
            await using var server = new NamedPipeServerStream(options.PipeName, PipeDirection.InOut, 1,
                PipeTransmissionMode.Byte, PipeOptions.Asynchronous);
            await using var client = new SteamNamedPipeHookClient(options);
            await using var events = client.SubscribeAsync(timeout.Token).GetAsyncEnumerator();
            var connected = server.WaitForConnectionAsync(timeout.Token);
            var received = events.MoveNextAsync();
            await connected;
            await server.WriteAsync("appid=570\tprogress=12.5\tbytes=1024\tdepotid=111\n"u8.ToArray(), timeout.Token);
            Assert.True(await received);
            Assert.Equal(12.5d, events.Current.Progress);
            Assert.Equal(1024L, events.Current.BytesTransferred);
            Assert.Equal(111, events.Current.DepotId);
        }
        finally
        {
            CultureInfo.CurrentCulture = previous;
        }
    }
}
