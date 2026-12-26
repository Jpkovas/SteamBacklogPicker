using SteamDiscovery;

namespace SteamDiscovery.Tests;

internal sealed class FakePlatformProvider(bool isWindows, bool isLinux) : IPlatformProvider
{
    public bool IsWindows() => isWindows;

    public bool IsLinux() => isLinux;
}
