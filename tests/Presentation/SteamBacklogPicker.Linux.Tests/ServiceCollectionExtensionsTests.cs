using System.Runtime.InteropServices;
using FluentAssertions;
using Xunit;
using Microsoft.Extensions.DependencyInjection;
using SteamBacklogPicker.Linux.Composition;
using SteamBacklogPicker.Linux.Services.Notifications;
using SteamBacklogPicker.Linux.Services.Updates;
using SteamBacklogPicker.UI.Services.Localization;
using SteamBacklogPicker.UI.Services.Notifications;
using SteamBacklogPicker.UI.Services.Updates;

namespace SteamBacklogPicker.Linux.Tests;

public sealed class ServiceCollectionExtensionsTests
{
    [Fact]
    public void AddPlatformUserExperienceServices_ShouldBindLinuxImplementations_WhenPlatformIsLinux()
    {
        var services = new ServiceCollection();
        // The core of the application brings the texts of the notification.
        services.AddSingleton<ILocalizationService>(new LocalizationService());

        services.AddPlatformUserExperienceServices(OSPlatform.Linux);
        using var provider = services.BuildServiceProvider();

        provider.GetRequiredService<IToastNotificationService>().Should().BeOfType<LinuxToastNotificationService>();
        provider.GetRequiredService<IAppUpdateService>().Should().BeOfType<LinuxAppImageUpdateService>();
        provider.GetRequiredService<IFreedesktopNotificationClient>().Should().BeOfType<FreedesktopNotificationClient>();
    }

    [Fact]
    public void AddPlatformUserExperienceServices_ShouldBindFallbackImplementations_WhenPlatformIsNotLinux()
    {
        var services = new ServiceCollection();

        services.AddPlatformUserExperienceServices(OSPlatform.Windows);
        using var provider = services.BuildServiceProvider();

        provider.GetRequiredService<IToastNotificationService>().Should().BeOfType<NullToastNotificationService>();
        provider.GetRequiredService<IAppUpdateService>().Should().BeOfType<NoOpAppUpdateService>();
    }
}
