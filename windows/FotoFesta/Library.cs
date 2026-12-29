using FotoFesta.Core;

namespace FotoFesta;

/// <summary>Le foto trovate, la raccolta in uso e le impostazioni. Si usa solo dal thread della finestra.</summary>
public sealed class Library
{
    private readonly SettingsStore store;
    private CancellationTokenSource? scan;

    public AppSettings Settings { get; private set; }
    /// <summary>Gli album delle cartelle scelte, dal più recente.</summary>
    public IReadOnlyList<Album> Albums { get; private set; } = [];
    public bool Scanning { get; private set; }

    /// <summary>Sono cambiate le foto, la raccolta in uso o le impostazioni.</summary>
    public event Action? Changed;
    /// <summary>Le impostazioni non si salvano: disco pieno o cartella protetta.</summary>
    public event Action? SaveFailed;

    public Library(SettingsStore store)
    {
        this.store = store;
        Settings = store.Load();
    }

    public static string Pictures => Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);

    public IReadOnlyList<string> Folders => Settings.Folders ?? (Pictures.Length > 0 ? [Pictures] : []);

    /// <summary>Le foto dimostrative, finché non ce ne sono altre.</summary>
    private static readonly Lazy<Album?> Demo = new(() =>
        MediaLibrary.Scan(new[] { Path.Combine(AppContext.BaseDirectory, "Demo") }).FirstOrDefault() is { } demo ? demo with { Name = App.Text["collection.demo"] } : null);

    public bool IsDemo => Albums.Count == 0;

    /// <summary>L'album in uso; null se si usano tutte le foto.</summary>
    public Album? Current => Albums.FirstOrDefault(album => MediaLibrary.PathComparer.Equals(album.Path, Settings.Album));

    public string Title => IsDemo ? App.Text["collection.demo"] : Current?.Name ?? App.Text["collection.all"];

    /// <summary>Quello che si vede nello slideshow, senza i video se non si vogliono.</summary>
    public IReadOnlyList<MediaItem> Items
    {
        get
        {
            IEnumerable<MediaItem> items = IsDemo ? Demo.Value?.Items ?? [] : Current?.Items ?? Albums.SelectMany(album => album.Items);
            return items.Where(item => Settings.Videos || !item.IsVideo).ToList();
        }
    }

    public string Detail
    {
        get
        {
            if (IsDemo) return Scanning ? App.Text["home.scanning"] : App.Text["home.demo_body"];
            var items = Items;
            var videos = items.Count(item => item.IsVideo);
            var parts = new List<string>();
            if (items.Count > videos || videos == 0) parts.Add(App.Text.Count("count.photos", items.Count - videos));
            if (videos > 0) parts.Add(App.Text.Count("count.videos", videos));
            if (Current is { } album && Path.GetDirectoryName(album.Path) is { } parent) parts.Add(MediaLibrary.NameOf(parent));
            return string.Join(" · ", parts);
        }
    }

    public void Update(Func<AppSettings, AppSettings> change)
    {
        Settings = change(Settings).Checked();
        if (!store.Save(Settings)) SaveFailed?.Invoke();
        Changed?.Invoke();
    }

    public void Use(Album? album) => Update(settings => settings with { Album = album?.Path });

    /// <summary>Aggiunge una cartella e ne usa le foto, se sono in una sola cartella.</summary>
    public async Task AddAsync(string folder)
    {
        folder = MediaLibrary.Normalize(folder);
        Update(settings => settings with { Folders = [.. Folders, folder] });
        await ScanAsync();
        if (Albums.FirstOrDefault(album => MediaLibrary.PathComparer.Equals(album.Path, folder)) is { } added) Use(added);
    }

    public Task RemoveAsync(string folder)
    {
        Update(settings => settings with { Folders = [.. Folders.Where(other => !MediaLibrary.PathComparer.Equals(other, folder))] });
        return ScanAsync();
    }

    /// <summary>Rilegge le cartelle; una lettura nuova ferma quella in corso.</summary>
    public async Task ScanAsync()
    {
        scan?.Cancel();
        var current = scan = new CancellationTokenSource();
        Scanning = true;
        Changed?.Invoke();
        var folders = Folders.ToList();
        try
        {
            var albums = await Task.Run(() => MediaLibrary.Scan(folders, current.Token), current.Token);
            if (current != scan) return;
            Albums = albums;
        }
        catch (OperationCanceledException) { return; }
        finally
        {
            if (current == scan) Scanning = false;
        }
        Changed?.Invoke();
    }
}
