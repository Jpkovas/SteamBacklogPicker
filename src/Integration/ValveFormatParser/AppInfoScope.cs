namespace ValveFormatParser;

/// <summary>
/// Limits what is materialized from appinfo.vdf. The file describes every app the Steam client has ever seen,
/// so loading all of it to answer questions about one library wastes most of the time and memory.
/// </summary>
/// <param name="AppIds">Apps to read. Null reads every app.</param>
/// <param name="Section">Top-level section to read, such as "common". Null reads every section.</param>
public sealed record class AppInfoScope(IReadOnlySet<uint>? AppIds = null, string? Section = null)
{
    public static AppInfoScope Everything { get; } = new();

    internal bool Includes(uint appId) => AppIds is null || AppIds.Contains(appId);
}
