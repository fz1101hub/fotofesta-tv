namespace FotoFesta.Core;

/// <summary>Una foto o un video in una cartella del PC.</summary>
/// <param name="OnlineOnly">Sta solo nel cloud (OneDrive, iCloud): aprirla la scarica.</param>
public sealed record MediaItem(string Path, bool IsVideo, DateTime Modified, bool OnlineOnly = false);

/// <summary>Una cartella che contiene foto o video.</summary>
public sealed record Album(string Path, string Name, IReadOnlyList<MediaItem> Items)
{
    public int Photos => Items.Count(item => !item.IsVideo);
    public int Videos => Items.Count(item => item.IsVideo);
    public DateTime Modified => Items.Max(item => item.Modified);

    /// <summary>La foto più recente già sul PC: per una copertina non si scarica niente dal cloud.</summary>
    public MediaItem? Cover => Items.Where(item => !item.IsVideo).OrderBy(item => item.OnlineOnly).ThenByDescending(item => item.Modified).FirstOrDefault();
}

/// <summary>Cerca le foto nelle cartelle scelte: ogni cartella con foto o video è un album.</summary>
public static class MediaLibrary
{
    // I formati che Windows sa aprire, alcuni con le estensioni gratuite del Microsoft Store (HEIF, AV1).
    private static readonly HashSet<string> PhotoTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        ".jpg", ".jpeg", ".jpe", ".jfif", ".png", ".gif", ".bmp", ".tif", ".tiff", ".webp", ".heic", ".heif", ".avif",
    };
    private static readonly HashSet<string> VideoTypes = new(StringComparer.OrdinalIgnoreCase) { ".mp4", ".m4v", ".mov", ".wmv", ".avi", ".mkv" };

    // Attributi dei file che il cloud tiene solo in rete: .NET non ha un nome per questi due.
    private const FileAttributes RecallOnOpen = (FileAttributes)0x0004_0000;
    private const FileAttributes RecallOnDataAccess = (FileAttributes)0x0040_0000;

    public static bool IsPhoto(string path) => PhotoTypes.Contains(Path.GetExtension(path));
    public static bool IsVideo(string path) => VideoTypes.Contains(Path.GetExtension(path));

    /// <summary>Gli album di tutte le cartelle, dal più recente. Una cartella che non si apre si salta.</summary>
    public static List<Album> Scan(IEnumerable<string> roots, CancellationToken cancel = default)
    {
        var albums = new List<Album>();
        // Le cartelle scelte possono stare una dentro l'altra: ognuna si legge una volta sola.
        var seen = new HashSet<string>(PathComparer);
        var waiting = new Stack<string>(roots.Select(Normalize).Reverse());
        while (waiting.TryPop(out var folder))
        {
            cancel.ThrowIfCancellationRequested();
            if (!seen.Add(folder)) continue;
            var items = new List<MediaItem>();
            try
            {
                foreach (var entry in new DirectoryInfo(folder).EnumerateFileSystemInfos())
                {
                    if (IsHidden(entry)) continue;
                    if (entry is DirectoryInfo directory)
                    {
                        // Un collegamento può riportare a una cartella più in alto e non finire mai.
                        if (directory.LinkTarget == null) waiting.Push(Normalize(directory.FullName));
                    }
                    else if (IsPhoto(entry.Name) || IsVideo(entry.Name))
                    {
                        var online = (entry.Attributes & (FileAttributes.Offline | RecallOnOpen | RecallOnDataAccess)) != 0;
                        items.Add(new MediaItem(entry.FullName, IsVideo(entry.Name), entry.LastWriteTime, online));
                    }
                }
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException or System.Security.SecurityException) { }
            if (items.Count == 0) continue;
            items.Sort((a, b) => NaturalOrder.Compare(Path.GetFileName(a.Path), Path.GetFileName(b.Path)));
            albums.Add(new Album(folder, NameOf(folder), items));
        }
        return [.. albums.OrderByDescending(album => album.Modified).ThenBy(album => album.Path, StringComparer.OrdinalIgnoreCase)];
    }

    public static StringComparer PathComparer => OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal;

    public static string Normalize(string path) => Path.TrimEndingDirectorySeparator(Path.GetFullPath(path));

    /// <summary>Il nome della cartella; per un disco intero la sua lettera.</summary>
    public static string NameOf(string path)
    {
        var name = Path.GetFileName(Path.TrimEndingDirectorySeparator(path));
        return name.Length > 0 ? name : path;
    }

    private static bool IsHidden(FileSystemInfo entry) =>
        entry.Name.StartsWith('.') || (entry.Attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0;
}

/// <summary>Ordine dei nomi come in Esplora file: "foto 9" prima di "foto 10".</summary>
public static class NaturalOrder
{
    public static int Compare(string a, string b)
    {
        int i = 0, j = 0;
        while (i < a.Length && j < b.Length)
        {
            if (char.IsAsciiDigit(a[i]) && char.IsAsciiDigit(b[j]))
            {
                var first = Digits(a, ref i);
                var second = Digits(b, ref j);
                var order = first.Length != second.Length ? first.Length.CompareTo(second.Length) : first.SequenceCompareTo(second);
                if (order != 0) return order;
            }
            else
            {
                var order = char.ToUpperInvariant(a[i++]).CompareTo(char.ToUpperInvariant(b[j++]));
                if (order != 0) return order;
            }
        }
        var rest = (a.Length - i).CompareTo(b.Length - j);
        return rest != 0 ? rest : string.CompareOrdinal(a, b);
    }

    private static ReadOnlySpan<char> Digits(string text, ref int index)
    {
        var start = index;
        while (index < text.Length && char.IsAsciiDigit(text[index])) index++;
        return text.AsSpan(start, index - start).TrimStart('0');
    }
}
