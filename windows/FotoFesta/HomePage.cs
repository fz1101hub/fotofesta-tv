using FotoFesta.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace FotoFesta;

/// <summary>La foto della Home, a tutta finestra: cambia ogni tanto fra quelle della raccolta in uso.</summary>
internal sealed partial class Backdrop : Grid
{
    private readonly Grid photos = new();
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(9) };
    private List<string> paths = [];
    private int index;

    public Backdrop()
    {
        Background = Ui.Brush(255, 8, 11, 20);
        Children.Add(photos);
        Children.Add(new Border { Background = Ui.Shade(0.6, 0, new Point(0, 0), new Point(0.65, 0)) });
        Children.Add(new Border { Background = Ui.Shade(0, 0.94, new Point(0, 0.35), new Point(0, 1)) });
        // Dietro i pulsanti della finestra.
        Children.Add(new Border { Background = Ui.Shade(0.55, 0, new Point(0, 0), new Point(0, 0.16)) });
        timer.Tick += (_, _) => Show(index + 1);
    }

    /// <summary>Foto da mostrare; se sono le stesse di prima non ricomincia.</summary>
    public void Use(IEnumerable<MediaItem> items)
    {
        var chosen = items.Where(item => !item.IsVideo && !item.OnlineOnly).Take(12).Select(item => item.Path).ToList();
        if (chosen.SequenceEqual(paths)) return;
        paths = chosen;
        Show(0);
    }

    /// <summary>Ferma i cambi quando la Home non si vede.</summary>
    public void Run(bool on)
    {
        Visibility = on ? Visibility.Visible : Visibility.Collapsed;
        if (on) timer.Start(); else timer.Stop();
    }

    private void Show(int next)
    {
        if (paths.Count == 0)
        {
            photos.Children.Clear();
            return;
        }
        next %= paths.Count;
        if (next == index && photos.Children.Count > 0 && paths.Count == 1) return;
        index = next;
        var source = Ui.Picture(paths[index], 1440);
        var image = new Image { Source = source, Stretch = Stretch.UniformToFill, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Opacity = 0 };
        photos.Children.Add(image);
        source.ImageOpened += (_, _) => Ui.Fade(image, 1, 1200, () =>
        {
            // Restano solo questa e quelle arrivate dopo.
            while (photos.Children.Count > 1 && photos.Children[0] != image) photos.Children.RemoveAt(0);
        });
        source.ImageFailed += (_, _) => photos.Children.Remove(image);
    }
}

/// <summary>Home «Cinema»: in basso la raccolta in uso, i pulsanti e gli album più recenti.</summary>
internal sealed partial class HomePage : ScrollPage
{
    private readonly Library library;
    private readonly MainWindow window;
    private readonly TextBlock title = Ui.Text("", 60, strong: true, lines: 2);
    private readonly TextBlock detail = Ui.Text("", 17, opacity: 0.88, lines: 1);
    private readonly Button play = new() { Content = Ui.Label("\uF5B0", App.Text["home.play"]), Height = 44, Padding = new Thickness(22, 0, 24, 0), Style = Ui.Style("AccentButtonStyle") };
    private readonly DropDownButton choose = new() { Content = Ui.Label("\uE8B9", App.Text["home.choose"]), Height = 44, Padding = new Thickness(20, 0, 18, 0) };
    private readonly Grid cards = new() { ColumnSpacing = 12 };
    private readonly Grid page = new() { Padding = new Thickness(36, 60, 36, 32) };
    private int columns;

    public HomePage(Library library, MainWindow window)
    {
        this.library = library;
        this.window = window;
        // Sta sopra una foto scura: testi chiari con qualunque tema.
        RequestedTheme = ElementTheme.Dark;
        title.LineHeight = 68;
        title.Margin = new Thickness(-2, 0, 0, 0);
        play.Click += (_, _) => window.StartSlideshow();

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12, Margin = new Thickness(0, 22, 0, 34) };
        buttons.Children.Add(play);
        buttons.Children.Add(choose);
        var content = new StackPanel { VerticalAlignment = VerticalAlignment.Bottom };
        content.Children.Add(Ui.Text(App.Text["home.kicker"], 17, opacity: 0.88));
        content.Children.Add(title);
        content.Children.Add(detail);
        content.Children.Add(buttons);
        content.Children.Add(cards);
        page.Children.Add(content);
        Body = page;
        SizeChanged += (_, size) =>
        {
            page.MinHeight = size.NewSize.Height;
            var fits = Math.Clamp((int)((size.NewSize.Width - 72) / 196), 2, 6);
            if (fits == columns) return;
            columns = fits;
            ShowCards();
        };
        Refresh();
    }

    public void Refresh()
    {
        title.Text = library.Title;
        detail.Text = library.Detail;
        play.IsEnabled = library.Items.Count > 0;
        choose.Flyout = Choices();
        ShowCards();
    }

    /// <summary>Tutte le foto e gli album più recenti, con il segno su quello in uso.</summary>
    private MenuFlyout Choices()
    {
        var menu = new MenuFlyout();
        void Add(string text, bool on, Action action)
        {
            var item = new RadioMenuFlyoutItem { Text = text, IsChecked = on, GroupName = "collection" };
            item.Click += (_, _) => action();
            menu.Items.Add(item);
        }
        if (!library.IsDemo)
        {
            Add(App.Text["collection.all"], library.Current == null, () => library.Use(null));
            foreach (var album in library.Albums.Take(8)) Add(album.Name, album == library.Current, () => library.Use(album));
            menu.Items.Add(new MenuFlyoutSeparator());
            var all = new MenuFlyoutItem { Text = App.Text["albums"], Icon = Ui.Icon("\uE8B9") };
            all.Click += (_, _) => window.ShowAlbums();
            menu.Items.Add(all);
        }
        var folder = new MenuFlyoutItem { Text = App.Text["albums.add"], Icon = Ui.Icon("\uE8F4") };
        folder.Click += async (_, _) => await window.PickFolderAsync();
        menu.Items.Add(folder);
        return menu;
    }

    private void ShowCards()
    {
        if (columns == 0) return;
        cards.Children.Clear();
        cards.ColumnDefinitions.Clear();
        for (var column = 0; column < columns; column++) cards.ColumnDefinitions.Add(new ColumnDefinition());
        // L'album in uso si vede sempre, anche se non è fra i più recenti.
        var shown = library.Albums.Take(columns).ToList();
        if (library.Current is { } current && !shown.Contains(current)) shown[^1] = current;
        for (var index = 0; index < shown.Count; index++)
        {
            var album = shown[index];
            var card = AlbumCards.Card(album, album == library.Current, () => library.Use(album == library.Current ? null : album));
            Grid.SetColumn(card, index);
            cards.Children.Add(card);
        }
    }
}
