using System.Runtime.InteropServices;
using Microsoft.Extensions.DependencyInjection;
using SteamBacklogPicker.Linux.Services.Export;
using SteamBacklogPicker.Linux.Services.Notifications;
using SteamBacklogPicker.Linux.Services.Updates;
using SteamBacklogPicker.UI.Composition;
using SteamBacklogPicker.UI.Services.Export;

namespace SteamBacklogPicker.Linux.Composition;

public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddPlatformUserExperienceServices(this IServiceCollection services, OSPlatform? platformOverride = null)
    {
        services.AddSingleton<IFreedesktopNotificationClient, FreedesktopNotificationClient>();
        // Factory registration: the fallback constructor takes an ILibraryExportDestination itself.
        services.AddSingleton<ILibraryExportDestination>(_ => new AvaloniaLibraryExportDestination());

        return services.AddPlatformUserExperienceServices<LinuxToastNotificationService, LinuxAppImageUpdateService>(
            OSPlatform.Linux,
            platformOverride);
    }
}
