using System.Globalization;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using FotoFesta.Core;
using Xunit;

public sealed class MediaLibraryTests : IDisposable
{
    private readonly string root = Directory.CreateTempSubdirectory("fotofesta").FullName;
    public void Dispose() => Directory.Delete(root, recursive: true);

    private string Add(string relative, int minutesAgo = 0)
    {
        var path = Path.Combine(root, relative.Replace('/', Path.DirectorySeparatorChar));
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, "x");
        File.SetLastWriteTime(path, DateTime.Now.AddMinutes(-minutesAgo));
        return path;
    }

    [Fact]
    public void EveryFolderWithPhotosIsAnAlbumNewestFirst()
    {
        Add("Mare/a.jpg", 50);
        Add("Mare/b.MP4", 40);
        Add("Montagna/Lago/c.HEIC", 5);
        Add("Documenti/lettera.docx");
        var albums = MediaLibrary.Scan([root], TestContext.Current.CancellationToken);
        Assert.Equal(["Lago", "Mare"], albums.Select(album => album.Name));
        Assert.Equal((1, 1), (albums[1].Photos, albums[1].Videos));
    }

    [Fact]
    public void HiddenEntriesAndMissingFoldersAreSkipped()
    {
        Add(".cache/a.jpg");
        Add("Festa/._a.jpg");
        Add("Festa/a.jpg");
        var album = Assert.Single(MediaLibrary.Scan([Path.Combine(root, "non c'è"), root], TestContext.Current.CancellationToken));
        Assert.Single(album.Items);
    }

    [Fact]
    public void FoldersChosenOneInsideTheOtherAreReadOnce()
    {
        Add("Festa/a.jpg");
        Assert.Single(MediaLibrary.Scan([Path.Combine(root, "Festa"), root, root + Path.DirectorySeparatorChar], TestContext.Current.CancellationToken));
    }

    [Fact]
    public void ALinkToAParentFolderDoesNotLoop()
    {
        Add("Festa/a.jpg");
        try { Directory.CreateSymbolicLink(Path.Combine(root, "Festa", "su"), root); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { return; }
        Assert.Single(MediaLibrary.Scan([root], TestContext.Current.CancellationToken));
    }

    [Fact]
    public void PhotosFollowTheOrderOfFileExplorer()
    {
        foreach (var name in new[] { "foto 10.jpg", "Foto 9.jpg", "foto 1.jpg", "foto 002.jpg" }) Add("A/" + name);
        var album = Assert.Single(MediaLibrary.Scan([root], TestContext.Current.CancellationToken));
        Assert.Equal(["foto 1.jpg", "foto 002.jpg", "Foto 9.jpg", "foto 10.jpg"], album.Items.Select(item => Path.GetFileName(item.Path)));
    }

    [Fact]
    public void TheCoverIsNeverAVideoAndPrefersPhotosAlreadyOnThePC()
    {
        var now = DateTime.Now;
        MediaItem video = new("v.mp4", true, now), online = new("o.jpg", false, now, OnlineOnly: true), local = new("l.jpg", false, now.AddDays(-9));
        Assert.Equal(local, new Album("a", "a", [video, online, local]).Cover);
        Assert.Equal(online, new Album("a", "a", [video, online]).Cover);
        Assert.Null(new Album("a", "a", [video]).Cover);
    }
}

public sealed class PlaybackTests
{
    [Fact]
    public void InOrderItGoesAroundBothWays()
    {
        var order = new PlaybackOrder();
        order.Reset(3, shuffle: false);
        Assert.Equal([1, 2, 0], [order.Next(0), order.Next(1), order.Next(2)]);
        Assert.Equal(2, order.Previous(0));
    }

    [Theory, InlineData(2), InlineData(3), InlineData(40)]
    public void ShuffledEveryPhotoAppearsOncePerRoundWithoutRepeats(int count)
    {
        for (var seed = 0; seed < 50; seed++)
        {
            var order = new PlaybackOrder(new Random(seed));
            order.Reset(count, shuffle: true, current: 1);
            var current = 1;
            for (var round = 0; round < 4; round++)
            {
                var seen = new HashSet<int> { current };
                for (var step = 1; step < count; step++) Assert.True(seen.Add(current = order.Next(current)));
                var last = current;
                current = order.Next(current);
                Assert.NotEqual(last, current);
                Assert.Equal(last, order.Previous(current));
            }
        }
    }

    [Theory, InlineData(0), InlineData(1)]
    public void WithNoneOrOnePhotoItStaysThere(int count)
    {
        var order = new PlaybackOrder();
        order.Reset(count, shuffle: true);
        Assert.Equal((0, 0), (order.Next(0), order.Previous(0)));
    }

    [Fact]
    public void TheMovementNeverShowsTheEdgeOfThePhoto()
    {
        foreach (var id in Enumerable.Range(0, 200).Select(n => $"foto {n}.jpg"))
        {
            var motion = KenBurnsMotion.For(id);
            Assert.Equal(motion, KenBurnsMotion.For(id));
            Assert.NotEqual(motion.StartScale, motion.EndScale);
            foreach (var scale in new[] { motion.StartScale, motion.EndScale })
            {
                Assert.InRange(scale, 1, KenBurnsMotion.MaxZoom);
                Assert.True(Math.Abs(KenBurnsMotion.Offset(motion.DirectionX, scale)) <= (scale - 1) / 2);
                Assert.True(Math.Abs(KenBurnsMotion.Offset(motion.DirectionY, scale)) <= (scale - 1) / 2);
            }
        }
    }
}

public sealed class SettingsTests : IDisposable
{
    private readonly string folder = Directory.CreateTempSubdirectory("fotofesta").FullName;
    private string PathOf(string name) => Path.Combine(folder, "nuova", name);
    public void Dispose() => Directory.Delete(folder, recursive: true);

    [Fact]
    public void SettingsComeBackAsTheyWere()
    {
        var store = new SettingsStore(PathOf("s.json"));
        Assert.Equal(new AppSettings(), store.Load());
        var settings = new AppSettings { Folders = ["C:\\Foto"], Album = "C:\\Foto\\Mare", IntervalSeconds = 20, Shuffle = true, Fit = FitMode.Crop, Theme = AppTheme.Dark };
        Assert.True(store.Save(settings));
        var loaded = store.Load();
        Assert.Equal(settings.Folders, loaded.Folders);
        Assert.Equal(settings, loaded with { Folders = settings.Folders });
    }

    [Theory]
    [InlineData("non è json")]
    [InlineData("null")]
    [InlineData("""{"IntervalSeconds":-2147483648,"Fit":77,"Theme":-1,"Folders":["",null]}""")]
    public void ADamagedFileNeverStopsTheApp(string text)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(PathOf("s.json"))!);
        File.WriteAllText(PathOf("s.json"), text);
        var settings = new SettingsStore(PathOf("s.json")).Load();
        Assert.Contains(settings.IntervalSeconds, AppSettings.Intervals);
        Assert.True(Enum.IsDefined(settings.Fit) && Enum.IsDefined(settings.Theme));
        Assert.True(settings.Folders is null or { Count: 0 });
    }
}

public sealed partial class TextsTests
{
    [GeneratedRegex(@"\{\d+\}")] private static partial Regex Placeholder { get; }
    [GeneratedRegex(@"(?:Text|T)\[""([a-z_.]+)""")] private static partial Regex Used { get; }
    [GeneratedRegex(@"Count\(""([a-z_.]+)""")] private static partial Regex Counted { get; }

    private static string Sources([CallerFilePath] string file = "") => Path.Combine(Path.GetDirectoryName(file)!, "..", "FotoFesta");

    [Fact]
    public void EveryLanguageHasTheSameTextsAndPlaceholders()
    {
        var english = new Texts(new CultureInfo("en"));
        foreach (var language in Texts.Languages)
        {
            var texts = new Texts(new CultureInfo(language));
            Assert.Equal(language, texts.Language);
            Assert.Equal(english.Keys.Order(), texts.Keys.Order());
            foreach (var key in english.Keys)
            {
                Assert.NotEmpty(texts[key]);
                Assert.Equal(Placeholder.Matches(english[key]).Select(m => m.Value).Order(), Placeholder.Matches(texts[key]).Select(m => m.Value).Order());
            }
        }
    }

    [Fact]
    public void TheAppUsesOnlyTextsThatExistAndAllOfThem()
    {
        var code = string.Concat(Directory.GetFiles(Sources(), "*.cs").Select(File.ReadAllText));
        var used = Used.Matches(code).Select(m => m.Groups[1].Value)
            .Concat(Counted.Matches(code).SelectMany(m => new[] { m.Groups[1].Value + ".one", m.Groups[1].Value + ".other" })).ToHashSet();
        Assert.Equal(new Texts(new CultureInfo("it")).Keys.Order(), used.Order());
    }

    [Fact]
    public void PluralsAndUnknownLanguages()
    {
        Assert.Equal("1 photo", new Texts(new CultureInfo("ja")).Count("count.photos", 1));
        Assert.Equal("2 photos", new Texts(new CultureInfo("en-GB")).Count("count.photos", 2));
        Assert.Equal("0 photo", new Texts(new CultureInfo("fr-FR")).Count("count.photos", 0));
        Assert.Equal("chiave.sbagliata", new Texts(new CultureInfo("it"))["chiave.sbagliata"]);
    }
}
