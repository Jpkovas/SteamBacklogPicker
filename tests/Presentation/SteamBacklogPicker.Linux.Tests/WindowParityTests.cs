using System.Reflection;
using System.Text.RegularExpressions;
using FluentAssertions;
using SteamBacklogPicker.UI.ViewModels;
using Xunit;

namespace SteamBacklogPicker.Linux.Tests;

/// <summary>What one window offers, the other one offers too. The macOS tests compare the texts of the Linux window with their own.</summary>
public sealed class WindowParityTests
{
    /// <summary>Help for screen readers that only the Windows window has.</summary>
    private static readonly string[] OnlyWindowsTexts = ["Filters_DrawButton_HelpText", "Filters_SelectCollection_HelpText"];

    /// <summary>Names too common to tell what a window does with them.</summary>
    private static readonly string[] CommonNames = ["Count", "Entry", "Id"];

    [Fact]
    public void Windows_ShouldShowTheSameTexts()
    {
        var windows = Texts("SteamBacklogPicker.UI", "*.xaml");
        var linux = Texts("SteamBacklogPicker.Linux", "*.axaml");

        linux.Should().HaveCountGreaterThan(50);
        windows.Except(OnlyWindowsTexts).Should().BeEquivalentTo(linux);
    }

    [Fact]
    public void Windows_ShouldUseTheSameMembersOfTheSharedViewModels()
    {
        var members = typeof(MainViewModel).Assembly.GetExportedTypes()
            .Where(type => type.Namespace == typeof(MainViewModel).Namespace)
            .SelectMany(type => type.GetProperties(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly))
            .Select(property => property.Name).Distinct().Except(CommonNames).ToArray();
        var windows = Words("SteamBacklogPicker.UI", "*.xaml", "*.cs");
        var linux = Words("SteamBacklogPicker.Linux", "*.axaml", "*.cs");

        members.Where(linux.Contains).Should().HaveCountGreaterThan(100);
        members.Where(windows.Contains).Should().BeEquivalentTo(members.Where(linux.Contains));
    }

    private static HashSet<string> Texts(string project, string pattern)
        => Sources(project, pattern).SelectMany(source => Regex.Matches(source, @"\{DynamicResource (\w+_\w+)\}")).Select(match => match.Groups[1].Value).ToHashSet();

    private static HashSet<string> Words(string project, params string[] patterns)
        => patterns.SelectMany(pattern => Sources(project, pattern)).SelectMany(source => Regex.Matches(source, @"\w+")).Select(match => match.Value).ToHashSet();

    private static IEnumerable<string> Sources(string project, string pattern)
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "SteamBacklogPicker.sln"))) directory = directory.Parent;
        directory.Should().NotBeNull("the tests compare the sources of a checkout");

        var root = Path.Combine(directory!.FullName, "src", "Presentation", project);
        return Directory.EnumerateFiles(root, pattern, SearchOption.AllDirectories)
            .Where(path => !Path.GetRelativePath(root, path).Split(Path.DirectorySeparatorChar).Any(part => part is "bin" or "obj"))
            .Select(File.ReadAllText);
    }
}
