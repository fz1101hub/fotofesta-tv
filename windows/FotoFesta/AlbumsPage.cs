using FotoFesta.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace FotoFesta;

/// <summary>Le schede degli album: si creano solo quelle visibili, anche con migliaia di cartelle.</summary>
internal sealed partial class AlbumCards(Library library) : IElementFactory
{
    public static Button Card(Album album, bool inUse, Action action, double height = 128)
    {
        var parts = new List<string>();
        if (album.Photos > 0) parts.Add(App.Text.Count("count.photos", album.Photos));
        if (album.Videos > 0) parts.Add(App.Text.Count("count.videos", album.Videos));
        return Ui.PhotoCard(album.Name, string.Join(" · ", parts), album.Cover?.Path, inUse, action, height);
    }

    public UIElement GetElement(ElementFactoryGetArgs args)
    {
        var album = library.Albums[(int)args.Data];
        return Card(album, album == library.Current, () => library.Use(album == library.Current ? null : album), 160);
    }

    public void RecycleElement(ElementFactoryRecycleArgs args) { }
}

/// <summary>Cartelle in cui cercare e album trovati.</summary>
internal sealed partial class AlbumsPage : ScrollPage
{
    private readonly Library library;
    private readonly StackPanel sources = new() { Spacing = 4 };
    private readonly TextBlock empty = Ui.Text(App.Text["albums.none"], 14, opacity: 0.75);
    private readonly ProgressBar progress = new() { IsIndeterminate = true };
    private readonly ItemsRepeater albums;

    public AlbumsPage(Library library, MainWindow window)
    {
        this.library = library;
        albums = new ItemsRepeater
        {
            Layout = new UniformGridLayout { MinItemWidth = 230, MinItemHeight = 160, MinColumnSpacing = 12, MinRowSpacing = 12, ItemsStretch = UniformGridLayoutItemsStretch.Fill },
            ItemTemplate = new AlbumCards(library),
        };
        var add = new Button { Content = Ui.Label("\uE8F4", App.Text["albums.add"], 14), Style = Ui.Style("AccentButtonStyle") };
        add.Click += async (_, _) => await window.PickFolderAsync();
        var refresh = new Button { Content = Ui.Label("\uE72C", App.Text["albums.refresh"], 14) };
        refresh.Click += async (_, _) => await library.ScanAsync();
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Children = { add, refresh } };

        Body = new StackPanel
        {
            Spacing = 16,
            Padding = new Thickness(36, 20, 36, 36),
            Children =
            {
                Ui.Text(App.Text["albums"], 28, strong: true),
                Ui.Text(App.Text["albums.body"], 14, opacity: 0.75),
                Ui.Text(App.Text["albums.sources"], 14, strong: true),
                sources,
                buttons,
                progress,
                empty,
                albums,
            },
        };
        Refresh();
    }

    public void Refresh()
    {
        progress.Visibility = library.Scanning ? Visibility.Visible : Visibility.Collapsed;
        empty.Visibility = !library.Scanning && library.Albums.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        albums.ItemsSource = Enumerable.Range(0, library.Albums.Count).Cast<object>().ToList();
        sources.Children.Clear();
        foreach (var folder in library.Folders)
        {
            var row = SettingsPage.Row("\uE8B7", MediaLibrary.NameOf(folder), folder,
                Ui.IconButton("\uE711", App.Text["albums.remove", MediaLibrary.NameOf(folder)], async () => await library.RemoveAsync(folder), 32));
            sources.Children.Add(row);
        }
    }
}
