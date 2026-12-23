using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace SteamTestUtilities.ValveFormat;

/// <summary>An ordered Valve object. Values are strings, integers or nested objects.</summary>
public sealed class ValveObject : List<KeyValuePair<string, object>>
{
    public ValveObject Set(string key, object? value)
    {
        if (value is not null) Add(new KeyValuePair<string, object>(key, value));
        return this;
    }

    /// <summary>Steam stores lists as objects keyed by position.</summary>
    public static ValveObject FromList<T>(IEnumerable<T> values) where T : notnull
    {
        var list = new ValveObject();
        var index = 0;
        foreach (var value in values) list.Set((index++).ToString(CultureInfo.InvariantCulture), value);
        return list;
    }
}

/// <summary>Writes the text and binary formats used by the Steam client, so tests can exercise the real parsers.</summary>
public static class ValveDocumentWriter
{
    private const uint AppInfoMagic = 0x07564400;
    private const uint AppInfoVersion = 41;
    private const int EntryMetadataLength = 60;
    private const uint ChangeNumber = 1;

    public static string ToText(string name, ValveObject root)
    {
        var builder = new StringBuilder();
        AppendText(builder, name, root, 0);
        return builder.ToString();
    }

    /// <summary>Builds appinfo.vdf in the current client format, with its shared string table.</summary>
    public static void WriteAppInfo(Stream output, IEnumerable<KeyValuePair<uint, ValveObject>> apps)
    {
        using var writer = new BinaryWriter(output, Encoding.UTF8, leaveOpen: true);
        var keys = new Dictionary<string, uint>(StringComparer.Ordinal);
        writer.Write(AppInfoMagic | AppInfoVersion);
        writer.Write(1u);
        writer.Write(0L);
        foreach (var (appId, sections) in apps)
        {
            using var payload = new MemoryStream();
            using (var entry = new BinaryWriter(payload, Encoding.UTF8, leaveOpen: true))
            {
                WriteBinary(entry, "appinfo", sections, keys);
                entry.Write((byte)8);
            }

            writer.Write(appId);
            writer.Write((uint)(EntryMetadataLength + payload.Length));
            // The client discards the whole file when an entry has no change number or a hash that is not the one of its data.
            writer.Write(new byte[EntryMetadataLength - sizeof(uint) - SHA1.HashSizeInBytes]);
            writer.Write(ChangeNumber);
            writer.Write(SHA1.HashData(payload.GetBuffer().AsSpan(0, (int)payload.Length)));
            writer.Write(payload.GetBuffer(), 0, (int)payload.Length);
        }

        writer.Write(0u);
        var tableOffset = output.Position;
        writer.Write((uint)keys.Count);
        foreach (var key in keys.Keys) WriteNullTerminated(writer, key);
        output.Position = 8;
        writer.Write(tableOffset);
        output.Position = output.Length;
    }

    private static void WriteBinary(BinaryWriter writer, string key, object value, Dictionary<string, uint> keys)
    {
        writer.Write(value switch { ValveObject => (byte)0, string => (byte)1, _ => (byte)2 });
        if (!keys.TryGetValue(key, out var index)) keys[key] = index = (uint)keys.Count;
        writer.Write(index);
        switch (value)
        {
            case ValveObject children:
                foreach (var (name, child) in children) WriteBinary(writer, name, child, keys);
                writer.Write((byte)8);
                break;
            case string text:
                WriteNullTerminated(writer, text);
                break;
            default:
                writer.Write(Convert.ToInt32(value, CultureInfo.InvariantCulture));
                break;
        }
    }

    private static void WriteNullTerminated(BinaryWriter writer, string value)
    {
        writer.Write(Encoding.UTF8.GetBytes(value));
        writer.Write((byte)0);
    }

    private static void AppendText(StringBuilder builder, string key, object value, int depth)
    {
        var indent = new string('\t', depth);
        builder.Append(indent).Append('"').Append(Escape(key)).Append('"');
        if (value is ValveObject children)
        {
            builder.Append('\n').Append(indent).Append("{\n");
            foreach (var (name, child) in children) AppendText(builder, name, child, depth + 1);
            builder.Append(indent).Append("}\n");
        }
        else
        {
            builder.Append("\t\t\"").Append(Escape(Convert.ToString(value, CultureInfo.InvariantCulture)!)).Append("\"\n");
        }
    }

    private static string Escape(string value) => value.Replace("\\", "\\\\", StringComparison.Ordinal).Replace("\"", "\\\"", StringComparison.Ordinal);
}
