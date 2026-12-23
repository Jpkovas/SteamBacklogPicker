using System.IO;
using System.Runtime.ExceptionServices;
using System.Threading;
using System.Windows;
using System.Windows.Threading;
using System.Xml.Linq;
using Xunit;

namespace SteamBacklogPicker.UI.Tests.Workspace;

/// <summary>
/// The application that all window tests share, because WPF allows one per process. It has the theme of the real one
/// and not its start up, which would read the Steam folder of this computer.
/// </summary>
public sealed class WpfApplicationFixture : IDisposable
{
    private readonly Thread _thread;
    private readonly Dispatcher _dispatcher;
    private Exception? _failure;

    public WpfApplicationFixture()
    {
        var started = new TaskCompletionSource<Dispatcher>();
        _thread = new Thread(() =>
        {
            try
            {
                var application = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                foreach (var source in ThemeSources())
                    application.Resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("pack://application:,,,/SteamBacklogPicker.UI;component/" + source) });
                started.SetResult(application.Dispatcher);
            }
            catch (Exception ex)
            {
                started.SetException(ex);
                return;
            }

            Dispatcher.Run();
        }) { IsBackground = true, Name = "WPF tests" };
        _thread.SetApartmentState(ApartmentState.STA);
        _thread.Start();
        _dispatcher = started.Task.GetAwaiter().GetResult();
        _dispatcher.UnhandledException += (_, e) =>
        {
            _failure ??= e.Exception;
            e.Handled = true;
        };
    }

    /// <summary>Runs a test on the thread of the application, and fails it when an event handler throws.</summary>
    public async Task RunAsync(Func<Task> test)
    {
        _failure = null;
        await await _dispatcher.InvokeAsync(test);
        if (_failure is not null) ExceptionDispatchInfo.Capture(_failure).Throw();
    }

    public void Dispose()
    {
        _dispatcher.InvokeShutdown();
        _thread.Join(TimeSpan.FromSeconds(10));
    }

    private static string[] ThemeSources()
    {
        var path = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "..", "..", "src", "Presentation", "SteamBacklogPicker.UI", "App.xaml"));
        return XDocument.Load(path).Descendants().Select(element => (string?)element.Attribute("Source")).OfType<string>().ToArray();
    }
}

[CollectionDefinition(Name)]
public sealed class WpfCollection : ICollectionFixture<WpfApplicationFixture>
{
    public const string Name = "WPF application";
}
